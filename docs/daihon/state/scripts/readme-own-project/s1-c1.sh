#!/usr/bin/env bash
# daihon-check: readme-own-project/s1-c1
# def-hash: sha256:bd487a8d304c7c00313a8414a2fa633caed4b709ff2b5eda79ce915e2036f2c1
# README.md の ## Project status の節の形を確かめる。
set -u

[ -f README.md ] || { echo "README.md がありません"; exit 1; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 節を取り出す（次の "## " 見出しの手前まで）
awk '/^## Project status[[:space:]]*$/{f=1;next} f&&/^## /{exit} f{print}' README.md > "${d}/section.md"
if [ ! -s "${d}/section.md" ]; then
  echo "## Project status の節が見つかりません"
  exit 1
fi

fail=0
ng() { echo "NG: $*"; fail=1; }

# 最初のコードブロックの中身と、コードブロックの外の行を分ける
awk -v cb="${d}/first_code.txt" -v out="${d}/outside.txt" '
  /^[[:space:]]*(```|~~~)/ { if (incode) { incode=0; if (!done) done=1 } else { incode=1; nblk++ }; next }
  incode { if (nblk==1) print > cb; next }
  { print > out }
' "${d}/section.md"
touch "${d}/first_code.txt" "${d}/outside.txt"

# 1. 最初のコードブロックに daihon status の行
if [ ! -s "${d}/first_code.txt" ]; then
  ng "節にコードブロックがありません"
elif ! grep -Eq '(^|[[:space:]])daihon status([[:space:]]|$)' "${d}/first_code.txt"; then
  ng "最初のコードブロックに daihon status の行がありません"
fi

# 2. 節に docs/daihon/
grep -Fq 'docs/daihon/' "${d}/section.md" || ng "節に docs/daihon/ がありません"

# 3. コードブロックの外の箇条書きの並び
#   並び = "- " で始まる行（字下げなし）が続くひとまとまり。
#   字下げした行（入れ子の項目や続きの行）は直前の項目に含め、項目としては数えない。
#   空行か、字下げのない箇条書きでない行（文）で並びが切れる。
#   出力: 並びの番号<TAB>項目の番号<TAB>項目の文
awk '
  function flush_item() { if (item != "") { print g "\t" n "\t" item; item="" } }
  /^- / { if (!ingrp) { g++; n=0; ingrp=1 } flush_item(); n++; item=$0; next }
  /^[[:space:]]*$/ { flush_item(); ingrp=0; next }
  /^[[:space:]]+/ { if (ingrp) { item = item " " $0 } ; next }
  { flush_item(); ingrp=0 }
  END { flush_item() }
' "${d}/outside.txt" > "${d}/items.tsv"

groups="$(cut -f1 "${d}/items.tsv" | sort -u | grep -c . || true)"
if [ "${groups}" != "2" ]; then
  ng "コードブロックの外の箇条書きの並びが ${groups} 個（2 個のはず）"
else
  for gi in 1 2; do
    cnt="$(awk -F'\t' -v g="${gi}" '$1==g' "${d}/items.tsv" | wc -l | tr -d ' ')"
    if [ "${cnt}" -lt 2 ] || [ "${cnt}" -gt 3 ]; then
      ng "${gi} 個目の並びの項目が ${cnt} 個（2〜3 個のはず）"
    fi
    awk -F'\t' -v g="${gi}" '$1==g' "${d}/items.tsv" | while IFS="$(printf '\t')" read -r _g idx text; do
      if ! printf '%s\n' "${text}" | grep -Eq '`[^`]+`'; then
        echo "NG: ${gi} 個目の並びの ${idx} 項目目にインラインコードがありません: ${text}"
        echo x >> "${d}/item_ng"
      fi
    done
  done
  [ -f "${d}/item_ng" ] && fail=1

  # 2 つ目の並びに codex と agy がインラインコードとして出ている
  awk -F'\t' '$1==2 {print $3}' "${d}/items.tsv" | grep -oE '`[^`]+`' > "${d}/codes2.txt" || true
  for name in codex agy; do
    if ! grep -Eq "^\`([^\`]*[^A-Za-z0-9_-])?${name}([^A-Za-z0-9_-][^\`]*)?\`\$" "${d}/codes2.txt"; then
      ng "2 つ目の並びに ${name} がインラインコードとして出ていません"
    fi
  done
fi

# 4. コードブロックの外に Japanese の語
grep -Ewq 'Japanese' "${d}/outside.txt" || ng "コードブロックの外に Japanese の語がありません"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: Project status の節の形は期待どおり"
exit 0
