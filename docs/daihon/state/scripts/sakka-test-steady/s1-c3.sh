#!/usr/bin/env bash
# daihon-check: sakka-test-steady/s1-c3
# def-hash: sha256:1789103a60d9ac909141881d0c5a86fc7ec9210fcb4612bc1f869c4719f149a0
# Sakka の CI の仕事が ea2ac44 から変わっておらず、テストを飛ばす・1 本ずつ走らせる設定が無いことを確かめる。

set -u

if [ ! -d Sakka ]; then
  echo "NG: Sakka フォルダが無い"
  exit 1
fi

fail=0

git -C Sakka diff --quiet ea2ac44 -- .github/workflows/ci.yml
ci=$?
echo "ci=${ci}"
if [ "${ci}" -ne 0 ]; then
  echo "NG: ci=${ci}（Sakka/.github/workflows/ci.yml が ea2ac44 と違う、または比べられない）"
  fail=1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

grep -rn -e '#\[ignore' -e 'test-threads' -e 'RUST_TEST_THREADS' Sakka/src Sakka/tests Sakka/Cargo.toml Sakka/.github/workflows > "${d}/grep.txt" 2>&1
g=$?
echo "grep=${g}"
if [ -s "${d}/grep.txt" ]; then
  first="$(head -n 1 "${d}/grep.txt")"
  echo "NG: grep が行を出した: ${first}"
  fail=1
fi
if [ "${g}" -ne 1 ]; then
  echo "NG: grep=${g}（期待は grep=1）"
  fail=1
fi

if ! ls -a Sakka > "${d}/ls.txt" 2>&1; then
  echo "NG: ls -a Sakka が失敗した"
  fail=1
elif grep -qx '\.cargo' "${d}/ls.txt"; then
  echo "NG: ls -a Sakka に .cargo がある"
  fail=1
fi

exit "${fail}"
