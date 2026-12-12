#!/usr/bin/env bash
# daihon-check: browser-view/s1-c2
# def-hash: sha256:dfc294a0a8723da9334a30fe656259d2fe21c5a1d71003f023eeb7965edc61f1
# 見本 v2 から書き出したページの「進み具合」と、状態ごとのシナリオの並び・見送りを確かめる。
set -u

ROOT="$(pwd)"
if ! command -v daihon >/dev/null 2>&1 && [ -x "${HOME}/Gekidan/.tools/bin/daihon" ]; then
  PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからないので実行できない" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2/." "${d}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${d}" || exit 1
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: 写した見本を commit できない"; exit 1; }
daihon view --out view.html > out.log 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon view --out が終了コード ${code} で終わった"
  cat out.log
  exit 1
fi
sed -e 's/<[^>]*>/ /g' view.html > view.txt

# 空白をまとめ、空行を落とした行（行番号つきで扱う）
sed -e 's/[[:space:]][[:space:]]*/ /g' -e 's/^ //' -e 's/ $//' view.txt | grep -v '^$' > lines.txt

fail=0
ng() { echo "NG: $*"; fail=1; }

# 見出しの行番号（from 行より後で最初に完全一致する行）
line_eq() { awk -v from="$1" -v pat="$2" 'NR > from && $0 == pat { print NR; exit }' lines.txt; }
# ID がことばとして出る最初の行番号（from 行より後）
line_id() { awk -v from="$1" -v id="$2" 'NR > from { n = split($0, w, " "); for (i = 1; i <= n; i++) if (w[i] == id) { print NR; exit } }' lines.txt; }

prog="$(line_eq 0 '進み具合')"
if [ -z "${prog}" ]; then
  ng "ページに「進み具合」の欄が無い"
  exit 1
fi
scen="$(line_eq "${prog}" 'シナリオ')"
if [ -z "${scen}" ]; then
  ng "「進み具合」のあとに「シナリオ」の欄が無い"
  exit 1
fi

# 進み具合の数
progtext="$(awk -v a="${prog}" -v b="${scen}" 'NR > a && NR < b' lines.txt | tr '\n' ' ')"
for want in '通った 0' '作業中 2' '手が要る 1' 'まだ確かめていない 1' '詳細なし 1' '見送り 2 本'; do
  case " ${progtext} " in
    *" ${want} "*) ;;
    *) ng "進み具合に「${want}」が出ない（出たもの: ${progtext}）" ;;
  esac
done

# 状態ごとの並び
g_need="$(line_eq "${scen}" '手が要る 1')"
g_work="$(line_eq "${scen}" '作業中 2')"
g_unv="$(line_eq "${scen}" 'まだ確かめていない 1')"
g_none="$(line_eq "${scen}" '詳細なし 1')"
[ -n "${g_need}" ] || ng "シナリオの一覧に「手が要る 1」の見出しが無い"
[ -n "${g_work}" ] || ng "シナリオの一覧に「作業中 2」の見出しが無い"
[ -n "${g_unv}" ] || ng "シナリオの一覧に「まだ確かめていない 1」の見出しが無い"
[ -n "${g_none}" ] || ng "シナリオの一覧に「詳細なし 1」の見出しが無い"
if [ "${fail}" -ne 0 ]; then exit 1; fi

if ! { [ "${g_need}" -lt "${g_work}" ] && [ "${g_work}" -lt "${g_unv}" ] && [ "${g_unv}" -lt "${g_none}" ]; }; then
  ng "シナリオの並びが 手が要る → 作業中 → まだ確かめていない → 詳細なし の順になっていない"
fi

# 詳細なしの組の終わり（次の組の見出しか見送りの見出し）
g_end="$(awk -v from="${g_none}" 'NR > from && ($0 ~ /^通った [0-9]+$/ || $0 ~ /^見送り [0-9]+ 本$/) { print NR; exit }' lines.txt)"
[ -n "${g_end}" ] || g_end="$(wc -l < lines.txt | tr -d ' ')"

found=""
in_group() { # id lo hi label → 見つかった行番号を found に入れる
  found="$(line_id "$2" "$1")"
  if [ -z "${found}" ] || [ "${found}" -ge "$3" ]; then
    ng "$1 が「$4」の組に並んでいない"
    found=""
  fi
}
in_group done-notify "${g_need}" "${g_work}" '手が要る'; ln_dn="${found}"
in_group session-start "${g_work}" "${g_unv}" '作業中'
in_group session-handoff "${g_work}" "${g_unv}" '作業中'; ln_sh="${found}"
in_group hotkey-resume "${g_unv}" "${g_none}" 'まだ確かめていない'
in_group session-archive "${g_none}" "$((g_end + 1))" '詳細なし'

if [ -n "${ln_dn}" ]; then
  sed -n "${ln_dn}p" lines.txt | grep -q '人の確認待ち' || ng "手が要るの done-notify の行に人の確認待ちであることが出ない"
fi
if [ -n "${ln_sh}" ]; then
  sed -n "${ln_sh}p" lines.txt | grep -q '落ちた' || ng "作業中の session-handoff の行に自動のチェックが落ちていることが出ない"
fi

# 見送りは理由つきで別に出る
dec="$(awk -v from="${scen}" 'NR > from && $0 ~ /^見送り [0-9]+ 本$/ { print NR; exit }' lines.txt)"
if [ -z "${dec}" ]; then
  ng "シナリオの一覧に見送りの欄が無い"
else
  for id in cloud-sync session-share-link; do
    ln="$(line_id "${dec}" "${id}")"
    if [ -z "${ln}" ]; then
      ng "見送りの欄に ${id} が出ない"
      continue
    fi
    row="$(sed -n "${ln}p" lines.txt)"
    if ! printf '%s\n' "${row}" | grep -Eq '理由: ?[^ ]' || printf '%s\n' "${row}" | grep -Eq '理由: ?（理由なし）'; then
      ng "見送りの ${id} に理由が出ない（行: ${row}）"
    fi
    early="$(awk -v a="${scen}" -v b="${dec}" -v id="${id}" 'NR > a && NR < b { n = split($0, w, " "); for (i = 1; i <= n; i++) if (w[i] == id) { print NR; exit } }' lines.txt)"
    [ -z "${early}" ] || ng "見送りの ${id} が状態ごとの組の中にも出ている"
  done
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
exit 0
