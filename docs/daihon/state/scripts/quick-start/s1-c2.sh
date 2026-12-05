#!/usr/bin/env bash
# daihon-check: quick-start/s1-c2
# def-hash: sha256:27bb6c678f28841e2e8068093fa49b7f40dc494467d193299002d070a0c57d26
# README.md と README.ja.md の Quick start の節で、コードブロックの外に `s1-c1` がコードとして書いてあるかを確かめる（読むだけ）
set -u

fail() { echo "FAIL: ${1}" >&2; exit 1; }

# Quick start の節のうち、コードブロックの外の行だけを出す（次の ## 見出しまで）
prose_of_quick_start() {
  awk '
    /^[[:space:]]*```/ { if (p) { infence = !infence; next } }
    !infence && /^## / { if (p) exit; if ($0 ~ /^## +Quick start/) p = 1 }
    p && !infence { print }
  ' "${1}"
}

# `s1-c1` または `session-handoff/s1-c1` のコード
code_re='`(session-handoff/)?s1-c1`'

for f in README.md README.ja.md; do
  [ -f "${f}" ] || fail "${f} が無い"
  prose="$(prose_of_quick_start "${f}")"
  [ -n "${prose}" ] || fail "${f} に Quick start の節が無い"
  printf '%s\n' "${prose}" | grep -Eq "${code_re}" \
    || fail "${f} の Quick start の節の、コードブロックの外に \`s1-c1\` がコードとして書いてない"
done

# README.ja.md: `s1-c1` のある文（「。」で区切る）に「わざと」がある
prose_ja="$(prose_of_quick_start README.ja.md)"
sentences="$(printf '%s\n' "${prose_ja}" | awk '{ gsub(/。/, "。\n"); print }')"
printf '%s\n' "${sentences}" | grep -E "${code_re}" | grep -q 'わざと' \
  || fail "README.ja.md の \`s1-c1\` のある文に「わざと」が無い"

echo "OK: README.md と README.ja.md の Quick start の節に \`s1-c1\` がコードとして書いてあり、日本語の文に「わざと」がある"
exit 0
