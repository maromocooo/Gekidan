#!/usr/bin/env bash
# daihon-check: readme-tag-notes/s2-c2
# def-hash: sha256:20a6ba04a7632377379a5982527883e6b787dedc8f399e340931de308bc4eb67
# README.md と README.ja.md の gekidan status を含む ## 節（その下の ### 節を含む）で、
# コードブロックの外の箇条書きの項目に、#70 と、インラインコードの gekidan ask・
# daihon approve persona がそろった項目があるかを見る。
set -u

check_one() {
  f="$1"
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    return 1
  fi
  awk -v fname="${f}" '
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
function hasnum(item,    t) {
  t = item " "
  return (t ~ /#70[^0-9]/)
}
BEGIN { nsec = 0 }
{
  line = $0
  sub(/\r$/, "", line)
  n++
  L[n] = line
  if (line ~ /^## /) { nsec++; secstart[nsec] = n; head[nsec] = line }
}
END {
  # gekidan status を含む ## 節を選ぶ。見出しに含むものを先に、無ければ範囲に含む最初の節
  sel = 0
  for (s = 1; s <= nsec; s++) if (index(head[s], "gekidan status")) { sel = s; break }
  if (!sel) {
    for (s = 1; s <= nsec && !sel; s++) {
      e = (s < nsec) ? secstart[s + 1] - 1 : n
      for (k = secstart[s]; k <= e; k++) if (index(L[k], "gekidan status")) { sel = s; break }
    }
  }
  if (!sel) { print "NG: " fname " に gekidan status を含む ## 節が無い"; exit 1 }
  e = (sel < nsec) ? secstart[sel + 1] - 1 : n
  incode = 0; inlist = 0; nitem = 0
  for (k = secstart[sel] + 1; k <= e; k++) {
    line = L[k]
    if (line ~ /^[ \t]*```/) { incode = !incode; inlist = 0; continue }
    if (incode) continue
    if (line ~ /^[ \t]*$/) { inlist = 0; continue }
    if (line ~ /^#/) { inlist = 0; continue }
    if (line ~ /^[-*+] /) { nitem++; item[nitem] = line; inlist = 1; continue }
    # 入れ子の項目と続きの行は親の項目に含める
    if (inlist) { item[nitem] = item[nitem] " " trim(line); continue }
  }
  if (nitem == 0) { print "NG: " fname " の " head[sel] " の節に、コードブロックの外の箇条書きの項目が無い"; exit 1 }
  found70 = 0; ok = 0
  for (k = 1; k <= nitem; k++) {
    t = item[k]
    if (!hasnum(t)) continue
    found70 = 1
    if (hascode(t, "gekidan ask") && hascode(t, "daihon approve persona")) ok = 1
  }
  if (!found70) { print "NG: " fname " の " head[sel] " の節に、#70 を含む箇条書きの項目が無い"; exit 1 }
  if (!ok) { print "NG: " fname " の " head[sel] " の節の #70 を含む項目に、インラインコードの gekidan ask と daihon approve persona がそろっていない"; exit 1 }
  print "OK: " fname " の " head[sel] " の節に、#70・gekidan ask・daihon approve persona がそろった項目がある"
  exit 0
}
' "${f}"
}

rc=0
check_one "README.md" || rc=1
check_one "README.ja.md" || rc=1
exit "${rc}"
