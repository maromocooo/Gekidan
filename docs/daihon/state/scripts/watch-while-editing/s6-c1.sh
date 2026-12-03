#!/usr/bin/env bash
# daihon-check: watch-while-editing/s6-c1
# def-hash: sha256:cfa7c666872eee062809e7ce0e13812dfeed4d6ab8db7a8bebcf705c6686e3e3
# Kantoku の README に、写し（スナップショット）で走る見張り・先行調査・通し稽古の説明があるかを確かめる。
set -u
export LC_ALL=C
readme="Kantoku/README.md"
if [ ! -f "${readme}" ]; then
  echo "NG: ${readme} が無い"
  exit 1
fi
d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
# 段落（空行で区切られたまとまり）ごとに 1 行へまとめる
awk 'BEGIN{RS=""} {gsub(/\n/, " "); print}' "${readme}" > "${d}/paras"

fail=0
# 1 つの段落に、渡した正規表現がすべて含まれるかを見る
para_has() {
  local label="$1"; shift
  local cur="${d}/paras" i=0 next
  for pat in "$@"; do
    i=$((i + 1))
    next="${d}/step.${i}"
    grep -Ei -- "${pat}" "${cur}" > "${next}" || true
    cur="${next}"
  done
  if [ -s "${cur}" ]; then
    echo "OK: ${label}"
  else
    echo "NG: ${label}"
    fail=1
  fi
  rm -f "${d}"/step.*
}

para_has "見張り・先行調査・通し稽古が、始めた時点の中身（commit していない変更を含む）の写しで走る" \
  'watch' 'spike' 'rehears' '(copy|snapshot)' 'uncommitted' 'start'
para_has "最中に作業中のフォルダを変えてよい（人の記録・Sakka の書き換え・commit を待たなくてよい）" \
  '(keep changing|may change|can change|free to change)[^.]*working folder' 'human' 'sakka' 'commit' '(without waiting|no need to wait|not (have to )?wait)'
para_has "結果は作業中のフォルダに書かれる" \
  '(written|recorded|goes|go) (back )?(to|in|into) the working folder'
para_has "最中に変わった分は次の見張りで確かめ直す" \
  'next watch[^.]*((checks?|verif(y|ies)) (it )?again|re-?(check|verif))'
para_has "強いモデルや Yakusha が自分で変えたときは今までどおり結果を使わない" \
  '(strong model|yakusha)[^.]*chang[^.]*(not used|discard|thrown away|ignored)' 'yakusha' 'strong model'
para_has "写しを置く場所" \
  '(copies|copy|snapshots?) (go|goes|are (placed|put|kept|stored|made)|live) (to|in|under|at) `[^`]+`'
para_has "写しの片づけ方（走り終えたら片づく）" \
  '(copy|snapshot)[^.]*(removed|deleted|cleaned)[^.]*(run|watch)[^.]*(ends|finishes|is over)'
para_has "止めた見張りの写しは次の見張りで片づく" \
  '(killed|stopped)[^.]*(removed|deleted|cleaned)[^.]*next watch'

exit "${fail}"
