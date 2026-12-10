#!/usr/bin/env bash
# daihon-check: yanked-crates-swap/s2-c3
# def-hash: sha256:cfa875e66316f0312cb3223c1b260bcc1417d5d1521a03cd2f1ef25766e3bca9
# Kantoku をネットなしで --locked でビルドし、kantoku-core の確かめを走らせ、
# Cargo.lock が書き換わっていないことを確かめる。
set -u

if ! command -v cargo >/dev/null 2>&1; then
  if [ -x "${HOME}/.cargo/bin/cargo" ]; then
    PATH="${HOME}/.cargo/bin:${PATH}"
  else
    echo "cargo が見つからないので実行できない" >&2
    exit 77
  fi
fi

if [ ! -f Kantoku/Cargo.lock ]; then
  echo "NG: Kantoku/Cargo.lock が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp Kantoku/Cargo.lock "${d}/Cargo.lock.orig"

fail=0

( cd Kantoku && cargo build --workspace --offline --locked ) >"${d}/build.log" 2>&1
build_code=$?
if [ "${build_code}" -ne 0 ]; then
  tail -n 30 "${d}/build.log" >&2
  echo "NG: cargo build --workspace --offline --locked が終了コード ${build_code} で落ちた"
  fail=1
fi

( cd Kantoku && cargo test -p kantoku-core --offline --locked ) >"${d}/test.log" 2>&1
test_code=$?
if [ "${test_code}" -ne 0 ]; then
  tail -n 30 "${d}/test.log" >&2
  echo "NG: cargo test -p kantoku-core --offline --locked が終了コード ${test_code} で落ちた"
  fail=1
fi

bad_lines="$(grep 'test result:' "${d}/build.log" "${d}/test.log" | grep -v ' 0 failed' || true)"
if [ -n "${bad_lines}" ]; then
  printf '%s\n' "${bad_lines}" >&2
  echo "NG: 0 failed でない test result: の行がある"
  fail=1
fi

if ! cmp -s "${d}/Cargo.lock.orig" Kantoku/Cargo.lock; then
  echo "NG: Kantoku/Cargo.lock が写しと中身が違う（書き換わった）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
