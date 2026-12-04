#!/usr/bin/env bash
# daihon-check: readme-own-project/s1-c1
# def-hash: sha256:b12deb81a168e645fe786e7c37b68cc45014eaaa0e8f302dceebd37f38dc3583
# README.md の ## Project status の節の形（コードブロック・箇条書きの並び・インラインコード・日付）を確かめる。
set -u

f="README.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 節を取り出す（見出しの次の行から、次の "## " 見出しの手前まで）
awk '
  /^## Project status[[:space:]]*$/ { f = 1; next }
  f && /^## / { exit }
  f { print }
' "${f}" > "${d}/section.md"

if [ ! -s "${d}/section.md" ]; then
  echo "NG: ## Project status の節が無いか空"
  exit 1
fi

# 節を解析する。
#  - code1.txt: 最初のコードブロックの中身
#  - outside.txt: コードブロックの外の行
#  - items.txt: トップレベルの箇条書きの項目 1 行 1 項目（"並びの番号<TAB>項目の文"）
awk -v d="${d}" '
  BEGIN { infence = 0; nfence = 0; list = 0; inlist = 0; cur = ""; curlist = 0 }
  function flush() {
    if (cur != "") { print curlist "\t" cur > (d "/items.txt"); cur = "" }
  }
  /^[[:space:]]*```/ {
    flush(); inlist = 0
    if (infence) { infence = 0 } else { infence = 1; nfence++ }
    next
  }
  infence {
    if (nfence == 1) print > (d "/code1.txt")
    next
  }
  {
    print > (d "/outside.txt")
  }
  /^- / {
    flush()
    if (!inlist) { list++; inlist = 1 }
    cur = $0; curlist = list
    next
  }
  /^[[:space:]]*$/ { flush(); inlist = 0; next }
  /^[[:space:]]+/ {
    # 入れ子の項目や折り返しの行は、いまの項目の続きとして扱う（項目としては数えない）
    if (inlist) { cur = cur " " $0; next }
  }
  { flush(); inlist = 0 }
  END { flush() }
' "${d}/section.md"

touch "${d}/code1.txt" "${d}/outside.txt" "${d}/items.txt"

fail=0
ng() { echo "NG: $*"; fail=1; }

# 1) 最初のコードブロックに daihon status の行
if ! grep -Eq '^[[:space:]]*daihon status([[:space:]]|$)' "${d}/code1.txt"; then
  ng "節の最初のコードブロックに daihon status の行が無い"
fi

# 2) 節に docs/daihon/
if ! grep -Fq 'docs/daihon/' "${d}/section.md"; then
  ng "節に docs/daihon/ が無い"
fi

# 3) 並びがちょうど 2 つ
nlists="$(cut -f1 "${d}/items.txt" | sort -u | grep -c .)"
if [ "${nlists}" -ne 2 ]; then
  ng "コードブロックの外の箇条書きの並びが ${nlists} 個（2 個のはず）"
fi

# 4) どちらも 2〜3 項目、どの項目にもインラインコード
for n in 1 2; do
  c="$(awk -F'\t' -v n="${n}" '$1 == n' "${d}/items.txt" | grep -c .)"
  if [ "${c}" -lt 2 ] || [ "${c}" -gt 3 ]; then
    ng "並び ${n} の項目が ${c} 個（2〜3 個のはず）"
  fi
done
nocode="$(awk -F'\t' '$2 !~ /`[^`]+`/' "${d}/items.txt" | grep -c .)"
if [ "${nocode}" -ne 0 ]; then
  ng "インラインコードの無い項目が ${nocode} 個ある"
fi

# 5) 2 つ目の並びに `codex` と `agy`
awk -F'\t' '$1 == 2 { print $2 }' "${d}/items.txt" > "${d}/list2.txt"
for w in codex agy; do
  if ! grep -Fq "\`${w}\`" "${d}/list2.txt"; then
    ng "2 つ目の並びに \`${w}\` がインラインコードとして無い"
  fi
done

# 6) 2 つ目の並びのどれか 1 項目に `write-script`・`review-changes`・2026-12-04・macOS・Claude Code
hit="$(grep -F '`write-script`' "${d}/list2.txt" | grep -F '`review-changes`' | grep -F '2026-12-04' | grep -F 'macOS' | grep -F 'Claude Code' | grep -c .)"
if [ "${hit}" -lt 1 ]; then
  ng "2 つ目の並びに、\`write-script\`・\`review-changes\`・2026-12-04・macOS・Claude Code がそろった項目が無い"
fi

# 7) コードブロックの外に Japanese
if ! grep -Fq 'Japanese' "${d}/outside.txt"; then
  ng "節のコードブロックの外に Japanese が無い"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: Project status の節は期待どおり"
exit 0
