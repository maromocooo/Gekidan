#!/usr/bin/env bash
# daihon-check: readme-tag-notes/s1-c1
# def-hash: sha256:7fd34f999b4099fc5c47d4250d88257a3221c8b7dda36f8acfc6b7450cf1cb7b
# README.md の ## Project status の節で、コードブロックの外の箇条書きの並びを数え、
# 2 つ目（直前の空でない行が "Tried once by hand:" で始まる）と 3 つ目の並びの項目を調べる。
set -u

f="README.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

awk '
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
# 項目の中のインラインコードに name が（空白か端で区切られた形で）出ているか
function hascode(item, name,    rest, i, j, span, padded) {
  rest = item
  while ((i = index(rest, "`")) > 0) {
    rest = substr(rest, i + 1)
    j = index(rest, "`")
    if (j == 0) break
    span = trim(substr(rest, 1, j - 1))
    rest = substr(rest, j + 1)
    padded = " " span " "
    if (index(padded, " " name " ") > 0) return 1
  }
  return 0
}
BEGIN { insec = 0; incode = 0; nlist = 0; inlist = 0; nitem = 0; prev = "" }
{
  line = $0
  sub(/\r$/, "", line)
  if (!insec) {
    if (line ~ /^## Project status/) insec = 1
    next
  }
  if (line ~ /^## /) exit
  if (line ~ /^[ \t]*```/) {
    incode = !incode
    inlist = 0
    next
  }
  if (incode) next
  if (line ~ /^[ \t]*$/) { inlist = 0; next }
  if (line ~ /^[-*+] /) {
    if (!inlist) {
      nlist++
      inlist = 1
      before[nlist] = prev
    }
    nitem++
    itemlist[nitem] = nlist
    itemtext[nitem] = line
    prev = line
    next
  }
  if (inlist) {
    # 入れ子の項目と続きの行は親の項目に含める
    itemtext[nitem] = itemtext[nitem] " " trim(line)
    prev = line
    next
  }
  prev = line
}
END {
  if (!insec) { print "NG: README.md に ## Project status の節が無い"; exit 1 }
  if (nlist < 2) { print "NG: Project status の節のコードブロックの外に、箇条書きの並びが 2 つ以上無い（" nlist " 個）"; exit 1 }
  b = trim(before[2])
  if (index(b, "Tried once by hand:") != 1) {
    print "NG: 2 つ目の並びの直前の空でない行が Tried once by hand: で始まらない（" b "）"
    exit 1
  }
  ok2 = 0
  for (k = 1; k <= nitem; k++) {
    if (itemlist[k] != 2) continue
    t = itemtext[k]
    if (index(t, "2026-12-07") && index(t, "macOS") && index(t, "Claude Code") \
        && hascode(t, "gekidan ask") && hascode(t, "kantoku auto-fix") && hascode(t, "dev")) ok2 = 1
  }
  if (!ok2) {
    print "NG: 2 つ目の並びに、2026-12-07・macOS・Claude Code と、インラインコードの gekidan ask・kantoku auto-fix・dev がそろった項目が無い"
    exit 1
  }
  if (nlist < 3) { print "NG: Project status の節のコードブロックの外に、3 つ目の箇条書きの並びが無い"; exit 1 }
  ok3 = 0
  for (k = 1; k <= nitem; k++) {
    if (itemlist[k] != 3) continue
    t = itemtext[k]
    if (index(t, "2026-12-07") && hascode(t, "owner_decision") && hascode(t, "agent_limit") \
        && hascode(t, "runs_per_day")) ok3 = 1
  }
  if (!ok3) {
    print "NG: 3 つ目の並びに、2026-12-07 と、インラインコードの owner_decision・agent_limit・runs_per_day がそろった項目が無い"
    exit 1
  }
  print "OK: 2 つ目と 3 つ目の並びに、期待どおりの項目がある"
  exit 0
}
' "${f}"
rc=$?
if [ "${rc}" -ne 0 ]; then
  exit 1
fi
exit 0
