#!/usr/bin/env bash
# daihon-check: script-start-busy-retry/s3-c1
# def-hash: sha256:6486e4531cf179b054b1a7930b36d4db2a2ece3510ccf4e09a2c1087269a189b
# 落ちたテストの中身が 72cceec と同じで、新しいパッケージも、テストを飛ばす・1 本ずつ走らせる書き方も足していないことを確かめる
set -u

base=72cceec
test_file=crates/kantoku-core/tests/watch_v2.rs

if ! git -C Kantoku cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "NG: Kantoku に ${base} の commit が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

extract() {
  awk '/fn first_run_scripts_with_the_strong_model_and_the_second_needs_no_model\(\)/{f=1} f{print} f&&/^}/{exit}'
}

if ! git -C Kantoku show "${base}:${test_file}" > "${d}/old.rs"; then
  echo "NG: ${base} の ${test_file} を読めない"
  exit 1
fi
if [ ! -f "Kantoku/${test_file}" ]; then
  echo "NG: 今の Kantoku/${test_file} が無い"
  exit 1
fi
extract < "${d}/old.rs" > "${d}/old_fn.txt"
extract < "Kantoku/${test_file}" > "${d}/new_fn.txt"

if [ ! -s "${d}/old_fn.txt" ]; then
  echo "NG: ${base} の ${test_file} から first_run_scripts_with_the_strong_model_and_the_second_needs_no_model を抜き出せない"
  exit 1
fi
if [ ! -s "${d}/new_fn.txt" ]; then
  echo "NG: 今の ${test_file} から first_run_scripts_with_the_strong_model_and_the_second_needs_no_model を抜き出せない"
  exit 1
fi
if ! cmp -s "${d}/old_fn.txt" "${d}/new_fn.txt"; then
  echo "NG: first_run_scripts_with_the_strong_model_and_the_second_needs_no_model の中身が ${base} と違う"
  diff "${d}/old_fn.txt" "${d}/new_fn.txt" | head -n 20 >&2
  exit 1
fi
if ! grep -qF 'assert_eq!(first.strong_calls, 2);' "${d}/new_fn.txt"; then
  echo "NG: 今の first_run_scripts_with_the_strong_model_and_the_second_needs_no_model に assert_eq!(first.strong_calls, 2); の行が無い"
  exit 1
fi

if ! git -C Kantoku show "${base}:Cargo.lock" > "${d}/old.lock"; then
  echo "NG: ${base} の Cargo.lock を読めない"
  exit 1
fi
if [ ! -f Kantoku/Cargo.lock ]; then
  echo "NG: 今の Kantoku/Cargo.lock が無い"
  exit 1
fi
grep '^name = ' "${d}/old.lock" | LC_ALL=C sort -u > "${d}/old_names.txt"
grep '^name = ' Kantoku/Cargo.lock | LC_ALL=C sort -u > "${d}/new_names.txt"
LC_ALL=C comm -13 "${d}/old_names.txt" "${d}/new_names.txt" > "${d}/added_names.txt"
if [ -s "${d}/added_names.txt" ]; then
  echo "NG: 今の Cargo.lock にだけある name の行がある: $(head -n 5 "${d}/added_names.txt" | tr '\n' ' ')"
  exit 1
fi

git -C Kantoku diff "${base}" -- .github crates Cargo.toml > "${d}/diff.txt"
grep -n -e '^+.*#\[ignore' -e '^+.*test-threads' -e '^+.*RUST_TEST_THREADS' -e '^+.*nextest' "${d}/diff.txt" > "${d}/grep_out.txt"
g=$?
if [ -s "${d}/grep_out.txt" ] || [ "${g}" -ne 1 ]; then
  echo "NG: 差分の grep が grep=${g} で、出た行: $(head -n 3 "${d}/grep_out.txt" | tr '\n' ' ')"
  exit 1
fi
echo "grep=${g}"
echo "ok: 落ちたテストは ${base} と同じ、新しいパッケージ無し、ignore・test-threads・nextest の追加無し"
exit 0
