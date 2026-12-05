#!/usr/bin/env bash
# daihon-check: quick-start/s1-c3
# def-hash: sha256:7586331e53795fb26784cf9f7c4a396969f24855f620476ed137c72b9896856a
# README.md と README.ja.md の、## Quick start の次の ## 節の箇条書きを見る。
# `kantoku fix` と `[y/N]` がどちらもインラインコードの項目か、そのすぐ次の項目に、
# 差分の語（英: diff/diffs、日: 差分）と merge の語が同じ項目にあるかを確かめる。
set -u

for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} がありません"
    exit 1
  fi
done

check_file() {
  file="$1"
  mode="$2"
  awk -v mode="${mode}" '
    function flush() {
      if (cur != "") { n++; item[n] = cur; cur = "" }
    }
    function has_code(s, want,    rest, p, q, span) {
      rest = s
      while ((p = index(rest, "`")) > 0) {
        rest = substr(rest, p + 1)
        q = index(rest, "`")
        if (q == 0) return 0
        span = substr(rest, 1, q - 1)
        rest = substr(rest, q + 1)
        if (index(span, want) > 0) return 1
      }
      return 0
    }
    function has_diff(s,    l) {
      if (mode == "ja") return index(s, "差分") > 0
      l = tolower(s)
      return (l ~ /(^|[^a-z])diffs?([^a-z]|$)/)
    }
    function has_merge(s) {
      return index(tolower(s), "merge") > 0
    }
    BEGIN { state = 0; incode = 0; n = 0; cur = "" }
    {
      line = $0
      if (state == 0) { if (line ~ /^## Quick start[ \t]*$/) state = 1; next }
      if (state == 1) { if (line ~ /^## /) state = 2; next }
      if (state == 2) {
        if (line ~ /^## /) { state = 3; next }
        if (line ~ /^[ \t]*(```|~~~)/) { flush(); incode = !incode; next }
        if (incode) next
        if (line ~ /^[ \t]*[-*+][ \t]+/) { flush(); cur = line; next }
        if (line ~ /^[ \t]*$/ || line ~ /^#/) { flush(); next }
        if (cur != "") cur = cur " " line
      }
    }
    END {
      flush()
      found = 0; ok = 0
      for (i = 1; i <= n; i++) {
        if (has_code(item[i], "kantoku fix") && has_code(item[i], "[y/N]")) {
          found = 1
          for (j = i; j <= i + 1 && j <= n; j++) {
            if (has_diff(item[j]) && has_merge(item[j])) ok = 1
          }
        }
      }
      if (!found) { print "NG: `kantoku fix` と `[y/N]` がどちらもコードの項目がありません"; exit 1 }
      if (!ok) { print "NG: その項目かすぐ次の項目に、差分の語と merge の語を両方含む項目がありません"; exit 1 }
      print "OK"
      exit 0
    }
  ' "${file}"
}

rc=0
out="$(check_file README.md en)" || rc=1
echo "README.md: ${out}"
out="$(check_file README.ja.md ja)" || rc=1
echo "README.ja.md: ${out}"
exit "${rc}"
