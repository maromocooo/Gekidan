#!/usr/bin/env bash
# daihon-check: readme-own-project/s2-c1
# def-hash: sha256:be0c912e2ad6321c72358f7a21c4542a9cf4dcc8a2c9f8b5eb2f46e15ca9f5b2
# README.md の Quick start の次の節（自分のプロジェクトで使い始める節）の形を確かめる。
set -u

f="README.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} がありません"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# Quick start の次の "## " 見出しの節（コードブロックの中の見出しは数えない）を取り出す
awk '
  BEGIN { inq = 0; ins = 0; fence = 0 }
  {
    line = $0
    isfence = (line ~ /^[ \t]*(```|~~~)/)
    if (!fence && line ~ /^## /) {
      if (ins) { exit }
      if (inq) { ins = 1; print line; next }
      if (line ~ /^## Quick start/) { inq = 1 }
      if (isfence) { fence = !fence }
      next
    }
    if (ins) { print line }
    if (isfence) { fence = !fence }
  }
' "${f}" > "${d}/sec.md"

if [ ! -s "${d}/sec.md" ]; then
  echo "NG: ## Quick start の次の ## 見出しの節が見つかりません"
  exit 1
fi

heading="$(head -n 1 "${d}/sec.md")"
echo "節の見出し: ${heading}"
title="${heading#\#\# }"
case "${title}" in
  "Quick start"*) ng "節の見出しが Quick start で始まっています: ${heading}" ;;
esac

# コードブロックの中身と外を分ける。ブロックの数も数える
awk -v incode="${d}/code.txt" -v outside="${d}/out.txt" '
  BEGIN { fence = 0; n = 0; printf "" > incode; printf "" > outside }
  NR == 1 { print > outside; next }
  /^[ \t]*(```|~~~)/ {
    if (!fence) { fence = 1; n++ } else { fence = 0 }
    next
  }
  { if (fence) { print n "\t" $0 > incode } else { print > outside } }
  END { print n }
' "${d}/sec.md" > "${d}/nblocks.txt"
nblocks="$(cat "${d}/nblocks.txt")"
if [ "${nblocks}" != "1" ]; then
  ng "節のコードブロックが 1 つではありません（${nblocks} 個）"
fi

# 空行と # で始まる注釈を除いたコマンドの行
cut -f2- "${d}/code.txt" | sed -e 's/^[ \t]*//' -e 's/[ \t]*$//' | grep -v '^$' | grep -v '^#' > "${d}/cmds.txt" || true
ncmd="$(wc -l < "${d}/cmds.txt" | tr -d ' ')"
echo "コマンドの行: ${ncmd} 行"
if [ "${ncmd}" -gt 5 ]; then
  ng "コマンドの行が 5 行を超えています（${ncmd} 行）"
fi

# PATH の行と、そのあとに sakka install / sakka write / kantoku watch / daihon view がこの順にある
order="$(awk '
  BEGIN { st = 0 }
  {
    if (st == 0 && index($0, "PATH") > 0 && index($0, "scripts/tools-dir.sh") > 0) { st = 1; next }
    if (st == 1 && index($0, "sakka install") == 1 && index($0, "--target claude") > 0) { st = 2; next }
    if (st == 2 && index($0, "sakka write") == 1) { st = 3; next }
    if (st == 3 && index($0, "kantoku watch") == 1) { st = 4; next }
    if (st == 4 && index($0, "daihon view") == 1) { st = 5; next }
  }
  END { print st }
' "${d}/cmds.txt")"
case "${order}" in
  5) : ;;
  0) ng "scripts/tools-dir.sh を含む PATH の行がありません" ;;
  1) ng "PATH の行のあとに sakka install（--target claude つき）で始まる行がありません" ;;
  2) ng "sakka install のあとに sakka write で始まる行がありません" ;;
  3) ng "sakka write のあとに kantoku watch で始まる行がありません" ;;
  4) ng "kantoku watch のあとに daihon view で始まる行がありません" ;;
  *) ng "コマンドの並びを読めません" ;;
esac

# 節のどこにも出てはいけない語
for w in 'sudo' '~/Gekidan' '$HOME/Gekidan' 'ANTHROPIC' 'OPENAI'; do
  if grep -F -q -- "${w}" "${d}/sec.md"; then
    ng "節に ${w} があります"
  fi
done

# コードブロックの外のインラインコード
grep -o '`[^`]*`' "${d}/out.txt" | sed -e 's/^`//' -e 's/`$//' > "${d}/inline.txt" || true
for name in 'claude' 'codex' 'agy' '--agent' 'KANTOKU_STRONG_MODEL' 'daihon approve persona' 'write-script'; do
  # インラインコードの中に、その名前が区切り（行頭・行末・空白・=）で区切られて出ていればよい
  if ! awk -v nm="${name}" '
      {
        s = $0
        while ((i = index(s, nm)) > 0) {
          pre = (i == 1) ? "" : substr(s, i - 1, 1)
          post = substr(s, i + length(nm), 1)
          if ((pre == "" || pre == " " || pre == "=") && (post == "" || post == " " || post == "=")) { found = 1; exit }
          s = substr(s, i + 1)
        }
      }
      END { exit(found ? 0 : 1) }
    ' "${d}/inline.txt"; then
    ng "コードブロックの外に ${name} のインラインコードがありません"
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: ${heading} の節は期待どおり"
exit 0
