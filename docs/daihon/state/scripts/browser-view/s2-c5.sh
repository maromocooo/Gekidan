#!/usr/bin/env bash
# daihon-check: browser-view/s2-c5
# def-hash: sha256:8408f73ba7497eab2ef778c099378903ab61b3d098bf9a1973c2f29e46074225
#
# s1-c1 の下ごしらえ（見本 Daihon/examples/v2 を一時フォルダに写して 1 回 commit し、1 回目のページを書き出す）と、
# s2-c1〜s2-c4 の操作（commit せずに台本を書き換え、done-notify の s2-c2 を「本文の字が小さい」で落とし、
# ページを書き出し直して view4.html まで作る）を踏んでから、s2-c5 の操作を行う。
# 「あなたがやること」の判断だけを見るので、見た回の区切りのための sleep は入れない。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for cmd in git daihon perl sed grep awk shasum find diff; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "${cmd} が見つからないので実行できない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "Daihon/examples/v2 が無いので実行できない" >&2
  exit 77
fi

d="$(mktemp -d)" || exit 77
trap 'rm -rf "${d}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2/." "${d}/" || { echo "NG: 見本を一時フォルダに写せない"; exit 1; }
cd "${d}" || { echo "NG: 一時フォルダに入れない"; exit 1; }

G() { git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false "$@"; }

# 下ごしらえ（s1-c1）
if ! { git init -q && G add -A && G commit -qm base && daihon view --out view.html && sed -e 's/<[^>]*>/ /g' view.html > view.txt; } >/dev/null 2>"${d}/prep.err"; then
  echo "NG: 下ごしらえ（s1-c1）が失敗した: $(tail -n 1 "${d}/prep.err")"
  exit 1
fi

# 下ごしらえ（s2-c1。commit しない）
if ! {
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' &&
  daihon view --out view.html --visit-gap 2s
} >/dev/null 2>"${d}/prep.err"; then
  echo "NG: 下ごしらえ（s2-c1）が失敗した: $(tail -n 1 "${d}/prep.err")"
  exit 1
fi

# 下ごしらえ（s2-c3・s2-c2・s2-c4）
if ! {
  daihon view --out view2.html --visit-gap 2s &&
  daihon view --out view3.html --visit-gap 2s &&
  daihon view --since HEAD --out since.html &&
  daihon view --out view4.html
} >/dev/null 2>"${d}/prep.err"; then
  echo "NG: 下ごしらえ（s2-c2〜s2-c4 の daihon view）が失敗した: $(tail -n 1 "${d}/prep.err")"
  exit 1
fi

# s2-c5 の操作
if ! sed -e 's/<[^>]*>/ /g' view4.html > view4.txt; then
  echo "NG: sed で view4.txt を作れない"
  exit 1
fi
count="$(grep -Eci '<button[^>]*>[^<]*(作り直しを頼む|あとで)' view4.html)"
if [ "${count}" != "0" ]; then
  echo "NG: grep が 0 でなく「${count}」と出た（作り直しを頼む・あとで のボタンがある）"
  exit 1
fi

# 「あなたがやること」の欄（次の「前回見たときからの変更」まで）
todo="$(awk '
  !on && /^[[:space:]]*あなたがやること/ { on = 1 }
  on && /^[[:space:]]*前回見たときからの変更/ { exit }
  on { print }
' view4.txt)"
if [ -z "${todo}" ]; then
  echo "NG: view4.txt に「あなたがやること」の欄が無い"
  exit 1
fi

# その中の判断のうち、done-notify の s2-c2 を指すもの（「判断」で始まる行から、次の「判断」「承認」「人の確認」で始まる行の前まで）
item="$(printf '%s\n' "${todo}" | awk '
  function flush() { if (blk != "" && hit && isjudge) { print blk; found = 1 } }
  /^[[:space:]]*(判断|承認|人の確認)[[:space:]]/ { if (!found) flush(); blk = ""; hit = 0; isjudge = ($0 ~ /^[[:space:]]*判断/) }
  { blk = blk $0 "\n"; t = $0; gsub(/[[:space:]]/, "", t); if (t ~ /done-notify/ && t ~ /s2-c2/) hit = 1 }
  END { if (!found) flush() }
')"
if [ -z "${item}" ]; then
  echo "NG: 「あなたがやること」の判断に、done-notify の s2-c2 が出ていない"
  exit 1
fi

flat="$(printf '%s' "${item}" | tr -d '[:space:]')"
fail=0
need() {
  case "${flat}" in
    *"$2"*) : ;;
    *) echo "NG: 「あなたがやること」の done-notify の s2-c2 の判断に $1 が出ていない"; fail=1 ;;
  esac
}
need "理由「本文の字が小さい」" "本文の字が小さい"
need "daihon check done-notify s2-c2 --pass の打ち方" "daihoncheckdone-notifys2-c2--pass"
need "「作り直しを頼むときは daihon view --serve のページで」の 1 行" "作り直しを頼むときはdaihonview--serveのページで"

exit "${fail}"
