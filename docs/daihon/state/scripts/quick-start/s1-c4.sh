#!/usr/bin/env bash
# daihon-check: quick-start/s1-c4
# def-hash: sha256:e2c3a216e6f751cb5d88f57f28abb0cb677259225ee6fbbf4fa604c31c0b12aa
# README.md の Quick start の節で、コードブロックの外の `s1-c1` をコードとして含む段落を調べる。
set -u

readme="README.md"
if [ ! -f "${readme}" ]; then
  echo "NG: ${readme} がありません" >&2
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# Quick start の節の、コードブロックの外の段落を取り出す（段落ごとに区切り記号の行を挟む）
awk '
  /^## Quick start[[:space:]]*$/ { f = 1; next }
  f && /^## / { exit }
  !f { next }
  /^[[:space:]]*(```|~~~)/ { incode = !incode; print "\x01"; next }
  incode { next }
  /^[[:space:]]*$/ { print "\x01"; next }
  { print }
' "${readme}" > "${d}/section.txt"

if [ ! -s "${d}/section.txt" ]; then
  echo "NG: Quick start の節が見つかりません" >&2
  exit 1
fi

# 段落ごとに判定する。s1-c1 がインラインコードの中にある行を含む段落だけを見る。
awk '
  function has_code_s1c1(line,   n, parts, i) {
    n = split(line, parts, "`")
    for (i = 2; i <= n; i += 2) if (i < n && parts[i] ~ /s1-c1/) return 1
    return 0
  }
  function has_kantoku_code(text,   n, parts, i) {
    n = split(text, parts, "`")
    for (i = 2; i <= n; i += 2) if (i < n && parts[i] ~ /^kantoku([^A-Za-z0-9_-]|$)/) return 1
    return 0
  }
  function check(   ok, j) {
    if (!hit) { para = ""; return }
    found++
    ok = 1
    if (index(para, "language of the sample script") > 0) {
      print "NG: 段落に \"language of the sample script\" があります"; ok = 0
    }
    if (para !~ /(^|[^A-Za-z])Japanese([^A-Za-z]|$)/) {
      print "NG: 段落に Japanese の語がありません"; ok = 0
    }
    if (para !~ /(^|[^A-Za-z])[Tt]ool/ && !has_kantoku_code(para)) {
      print "NG: 段落に tool で始まる語も kantoku のコードもありません"; ok = 0
    }
    if (!ok) { bad++; print "--- 段落:"; print para }
    para = ""; hit = 0
  }
  /^\x01$/ { check(); next }
  { para = (para == "" ? $0 : para " " $0); if (has_code_s1c1($0)) hit = 1 }
  END {
    check()
    if (found == 0) { print "NG: コードブロックの外に s1-c1 をコードとして含む段落がありません"; exit 1 }
    if (bad > 0) exit 1
    print "OK: s1-c1 の段落 " found " 個が期待どおり"
  }
' "${d}/section.txt"
