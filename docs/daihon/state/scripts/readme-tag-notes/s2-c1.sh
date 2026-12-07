#!/usr/bin/env bash
# daihon-check: readme-tag-notes/s2-c1
# def-hash: sha256:ff11feab04c44ad262d31c424eed613c11f083f88212341c3fa2fcf1a2e36a97
# README.md と README.ja.md の gekidan status を含む ## 節（その下の ### 節を含む）で、
# コードブロックの外の箇条書きの項目に、#69・インラインコードの daihon/state/approvals.json・
# commit・clone がそろった項目があるかを見る。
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
# 語の頭で w が出ているか（cloned・committed などの語形も同じ語として数える）
function hasword(item, w,    t) {
  t = " " tolower(item)
  return (t ~ ("[^a-z]" w))
}
function hasnum(item,    t) {
  t = item " "
  return (t ~ /#69[^0-9]/)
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
  found69 = 0; ok = 0
  for (k = 1; k <= nitem; k++) {
    t = item[k]
    if (!hasnum(t)) continue
    found69 = 1
    if (hascode(t, "daihon/state/approvals.json") && hasword(t, "commit") && hasword(t, "clone")) ok = 1
  }
  if (!found69) { print "NG: " fname " の " head[sel] " の節に、#69 を含む箇条書きの項目が無い"; exit 1 }
  if (!ok) { print "NG: " fname " の " head[sel] " の節の #69 を含む項目に、インラインコードの daihon/state/approvals.json と commit・clone の語がそろっていない"; exit 1 }
  print "OK: " fname " の " head[sel] " の節に、#69・daihon/state/approvals.json・commit・clone がそろった項目がある"
  exit 0
}
' "${f}"
}

rc=0
check_one "README.md" || rc=1
check_one "README.ja.md" || rc=1
exit "${rc}"
