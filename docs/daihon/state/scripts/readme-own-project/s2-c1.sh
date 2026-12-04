#!/usr/bin/env bash
# daihon-check: readme-own-project/s2-c1
# def-hash: sha256:c55f51dea89406781d98bd4a3366678bb32e3551269ad1f5cf970bb31dc62319
# README.md の Quick start の次の節を、コードの名前と日付と行の並びで確かめる。
set -u

f="README.md"
if [ ! -f "${f}" ]; then
  echo "README.md が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 節を取り出す（コードブロックの中の ## は見出しとみなさない）
awk '
  /^[ \t]*(```|~~~)/ { fence = !fence }
  !fence && /^## / {
    if (state == 2) exit
    if (state == 1) { state = 2; print; next }
    if ($0 ~ /^## Quick start[ \t]*$/) { state = 1; next }
  }
  state == 2 { print }
' "${f}" > "${d}/section"

if [ ! -s "${d}/section" ]; then
  echo "## Quick start の次の ## 見出しの節が見つからない"
  exit 1
fi

fail=0
ng() { echo "NG: $*"; fail=1; }

heading="$(head -n 1 "${d}/section" | sed 's/^## *//')"
echo "見出し: ${heading}"
case "${heading}" in
  "Quick start"*) ng "見出しが Quick start で始まる" ;;
esac

# コードブロックの中身、外の文、ブロックの数
awk -v code="${d}/code" -v out="${d}/outside" -v cnt="${d}/count" '
  NR == 1 { next }
  /^[ \t]*(```|~~~)/ { if (!fence) n++; fence = !fence; next }
  fence { print > code; next }
  { print > out }
  END { print n + 0 > cnt }
' "${d}/section"
touch "${d}/code" "${d}/outside"

nblocks="$(cat "${d}/count")"
[ "${nblocks}" = "1" ] || ng "コードブロックの数が ${nblocks} 個（1 個であるべき）"

# 空行と # で始まる注釈を除いた行
grep -v -E '^[[:space:]]*$' "${d}/code" | grep -v -E '^[[:space:]]*#' | sed -E 's/^[[:space:]]+//' > "${d}/cmds"
ncmd="$(wc -l < "${d}/cmds" | tr -d ' ')"
echo "コマンドの行数: ${ncmd}"
[ "${ncmd}" -le 6 ] || ng "コマンドの行が ${ncmd} 行（6 行以内であるべき）"

step="$(sed -E 's/^[[:space:]]+//' "${d}/code" | awk '
  BEGIN { step = 0 }
  {
    l = $0
    if (step == 0 && l ~ /PATH/ && index(l, "scripts/tools-dir.sh") > 0) { step = 1; next }
    if (step == 1 && l ~ /^sakka install/ && l ~ /--target[ \t]+claude([ \t]|$)/) { step = 2; next }
    if (step == 2 && l ~ /^sakka write/) { step = 3; next }
    if (step == 3 && l ~ /^kantoku watch/) { step = 4; next }
    if (step == 4 && l ~ /^kantoku fix/ && l ~ /--root[ \t]+\.([ \t]|$)/ && l ~ /--scenario/) { step = 5; next }
    if (step == 5 && l ~ /^daihon view/) { step = 6; next }
  }
  END { print step }
')"
case "${step}" in
  6) : ;;
  0) ng "scripts/tools-dir.sh を含む PATH の行が無い" ;;
  1) ng "PATH の行のあとに sakka install（--target claude つき）の行が無い" ;;
  2) ng "sakka install のあとに sakka write の行が無い" ;;
  3) ng "sakka write のあとに kantoku watch の行が無い" ;;
  4) ng "kantoku watch のあとに kantoku fix（--root . と --scenario つき）の行が無い" ;;
  5) ng "kantoku fix のあとに daihon view の行が無い" ;;
esac

# 節のどこにも無いもの
for w in 'sudo' '~/Gekidan' '$HOME/Gekidan' 'ANTHROPIC' 'OPENAI' 'stand-in'; do
  if grep -F -q -- "${w}" "${d}/section"; then
    ng "節に ${w} がある"
  fi
done

# インラインコードを取り出す（1 行に 1 つ）
spans() {
  awk '{
    s = $0
    while (match(s, /`+/)) {
      tick = substr(s, RSTART, RLENGTH)
      rest = substr(s, RSTART + RLENGTH)
      e = index(rest, tick)
      if (e == 0) break
      c = substr(rest, 1, e - 1)
      gsub(/^ +| +$/, "", c)
      print c
      s = substr(rest, e + RLENGTH)
    }
  }'
}

# インラインコードの集まりに、名前が語のまとまりとして出ているか
has_code() {
  # $1 = インラインコードの一覧ファイル, $2 = 名前
  awk -v w="$2" '
    { c = " " $0 " "; if (index(c, " " w " ") > 0) { found = 1 } }
    END { exit found ? 0 : 1 }
  ' "$1"
}

spans < "${d}/outside" > "${d}/spans"
for w in 'claude' 'codex' 'agy' '--agent' 'KANTOKU_STRONG_MODEL' 'daihon approve persona' 'write-script' 'review-changes'; do
  has_code "${d}/spans" "${w}" || ng "コードブロックの外に ${w} のインラインコードが無い"
done

# 箇条書きの項目（1 項目を 1 行に）
awk '
  /^[ \t]*[-*+][ \t]/ { if (item != "") print item; item = $0; next }
  /^[ \t]*$/ { if (item != "") print item; item = ""; next }
  /^#/ { if (item != "") print item; item = ""; next }
  { if (item != "") item = item " " $0 }
  END { if (item != "") print item }
' "${d}/outside" > "${d}/items"
nitems="$(wc -l < "${d}/items" | tr -d ' ')"
echo "箇条書きの項目: ${nitems}"

ok_fix=0
while IFS= read -r it; do
  printf '%s\n' "${it}" | spans > "${d}/ispans"
  if has_code "${d}/ispans" 'kantoku fix' && has_code "${d}/ispans" '[y/N]' && printf '%s\n' "${it}" | grep -q 'merge'; then
    ok_fix=1
  fi
done < "${d}/items"
[ "${ok_fix}" = "1" ] || ng "kantoku fix と [y/N] のインラインコードと merge の語が同じ項目にある箇条書きが無い"

if [ "${nitems}" -ge 1 ]; then
  last="$(tail -n 1 "${d}/items")"
  printf '%s\n' "${last}" | spans > "${d}/lspans"
  has_code "${d}/lspans" 'write-script' || ng "箇条書きの最後の項目に write-script のインラインコードが無い"
  has_code "${d}/lspans" 'review-changes' || ng "箇条書きの最後の項目に review-changes のインラインコードが無い"
  for w in '2026-12-04' 'macOS' 'Claude Code'; do
    printf '%s\n' "${last}" | grep -F -q -- "${w}" || ng "箇条書きの最後の項目に ${w} が無い"
  done
else
  ng "コードブロックの外に箇条書きが無い"
fi

if [ "${fail}" = "0" ]; then
  echo "OK: 期待どおり"
  exit 0
fi
exit 1
