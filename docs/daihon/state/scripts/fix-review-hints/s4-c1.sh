#!/usr/bin/env bash
# daihon-check: fix-review-hints/s4-c1
# def-hash: sha256:51dc6789ea9b07eb12753a97f6c7dd78f2a88fc821ca46da7db2bb665efe7296
# Kantoku の README（日本語と英語）に、修正ループの限界の文があるかを確かめる。
set -u

ja="Kantoku/README.ja.md"
en="Kantoku/README.md"

if [ ! -f "${ja}" ] || [ ! -f "${en}" ]; then
  echo "README が見つからない: ${ja} / ${en}"
  exit 1
fi
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので、ひらがなとカタカナの検査ができない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

grep -n '差分の中身' "${ja}" > "${d}/diff_ja.txt"
if [ ! -s "${d}/diff_ja.txt" ]; then
  echo "NG: ${ja} に「差分の中身」の行が無い"
  fail=1
fi

grep -n '着手前' "${ja}" > "${d}/start_ja.txt"
if [ ! -s "${d}/start_ja.txt" ]; then
  echo "NG: ${ja} に「着手前」の行が無い"
  fail=1
fi

grep -n 'contents of the diff' "${en}" > "${d}/diff_en.txt"
if [ ! -s "${d}/diff_en.txt" ]; then
  echo "NG: ${en} に 'contents of the diff' の行が無い"
  fail=1
fi

# 「差分の中身」の行に「merge の前に」がある
if [ -s "${d}/diff_ja.txt" ]; then
  if ! grep -q 'merge の前に' "${d}/diff_ja.txt"; then
    echo "NG: 「差分の中身」の行に「merge の前に」が無い"
    fail=1
  fi
fi

# 'contents of the diff' の行に 'before you merge' があり、ひらがなとカタカナが無い
if [ -s "${d}/diff_en.txt" ]; then
  if ! perl -CSD -ne 'if (/before you merge/ && !/[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) { $ok = 1 } END { exit($ok ? 0 : 1) }' "${d}/diff_en.txt"; then
    echo "NG: 'contents of the diff' の行に、'before you merge' があってひらがなとカタカナが無い行が無い"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 3 つの grep がどれも出て、日本語の行に「merge の前に」、英語の行に 'before you merge' があり、英語の行にひらがなとカタカナが無い"
exit 0
