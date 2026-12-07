#!/usr/bin/env bash
# daihon-check: gekidan-test-steady/s1-c3
# def-hash: sha256:cf702a7bd26e4d4aa075b3444e89e489cfe237dbccb5a6ec77e562f236ce0b40
# CI の仕事が 3a3fd16 から変わっていないこと、テストを飛ばす・1 本ずつにする書き方が無いこと、
# gekidan/.cargo が無いことを確かめる。
set -u

fail=0

git diff --quiet 3a3fd16 -- .github/workflows/gekidan.yml
ci=$?
echo "ci=${ci}"
if [ "${ci}" -ne 0 ]; then
  echo "NG: git diff --quiet 3a3fd16 -- .github/workflows/gekidan.yml が ci=${ci}（期待は ci=0）"
  fail=1
fi

out="$(grep -rn -e '#\[ignore' -e 'test-threads' -e 'RUST_TEST_THREADS' gekidan/src gekidan/Cargo.toml .github/workflows 2>&1)"
g=$?
echo "grep=${g}"
if [ -n "${out}" ]; then
  printf '%s\n' "${out}"
fi
if [ "${g}" -ne 1 ] || [ -n "${out}" ]; then
  first="$(printf '%s\n' "${out}" | head -n 1)"
  echo "NG: grep が grep=${g} で、出力がある（期待は出力なしで grep=1）: ${first}"
  fail=1
fi

listing="$(ls -a gekidan 2>&1)"
ls_code=$?
if [ "${ls_code}" -ne 0 ]; then
  echo "NG: ls -a gekidan が失敗した（終了コード ${ls_code}）"
  fail=1
elif printf '%s\n' "${listing}" | grep -qx '\.cargo'; then
  echo "NG: ls -a gekidan に .cargo がある"
  fail=1
fi

exit "${fail}"
