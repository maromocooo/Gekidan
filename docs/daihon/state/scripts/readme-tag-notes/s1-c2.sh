#!/usr/bin/env bash
# daihon-check: readme-tag-notes/s1-c2
# def-hash: sha256:096bacb364ebb89a5e173523071dcce06323ac793f5d21e492c486f8ac6f5fa8
# README.ja.md の ## いまの段階 の節で、コードブロックの外の箇条書きの並びを s1-c1 と同じ数え方で数え、
# 2 つ目と 3 つ目の並びの項目を調べる。
set -u

f="README.ja.md"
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
BEGIN { insec = 0; incode = 0; nlist = 0; inlist = 0; nitem = 0 }
{
  line = $0
  sub(/\r$/, "", line)
  if (!insec) {
    if (line ~ /^## いまの段階/) insec = 1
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
    }
    nitem++
    itemlist[nitem] = nlist
    itemtext[nitem] = line
    next
  }
  if (inlist) {
    # 入れ子の項目と続きの行は親の項目に含める
    itemtext[nitem] = itemtext[nitem] " " trim(line)
    next
  }
}
END {
  if (!insec) { print "NG: README.ja.md に ## いまの段階 の節が無い"; exit 1 }
  if (nlist < 2) { print "NG: いまの段階 の節のコードブロックの外に、箇条書きの並びが 2 つ以上無い（" nlist " 個）"; exit 1 }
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
  if (nlist < 3) { print "NG: いまの段階 の節のコードブロックの外に、3 つ目の箇条書きの並びが無い"; exit 1 }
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
