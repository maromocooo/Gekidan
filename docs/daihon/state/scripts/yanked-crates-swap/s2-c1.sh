#!/usr/bin/env bash
# daihon-check: yanked-crates-swap/s2-c1
# def-hash: sha256:3d07f7dc927691ff713b3a04b5f75e8db7581cd1c1553d3a44e5eb81ba5c933d
# Daihon/Cargo.lock を一時フォルダに写してから、Daihon で
# cargo build --workspace --offline --locked と cargo test --workspace --offline --locked を走らせ、
# どちらも終了コード 0、どの test result: の行も 0 failed、Cargo.lock が写しと同じかを確かめる。
set -u

PATH="${HOME}/.cargo/bin:${PATH}"
export PATH

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないので、この環境では確かめられない" >&2
  exit 77
fi

if [ ! -f Daihon/Cargo.lock ]; then
  echo "NG: Daihon/Cargo.lock が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp Daihon/Cargo.lock "${d}/Cargo.lock.orig"

fail=0

(cd Daihon && cargo build --workspace --offline --locked) >"${d}/build.log" 2>&1
build_code=$?
if [ "${build_code}" -ne 0 ]; then
  echo "NG: cargo build --workspace --offline --locked が終了コード ${build_code} で落ちた（$(grep -m1 -E '^error' "${d}/build.log" || true)）"
  fail=1
fi

(cd Daihon && cargo test --workspace --offline --locked) >"${d}/test.log" 2>&1
test_code=$?
if [ "${test_code}" -ne 0 ]; then
  echo "NG: cargo test --workspace --offline --locked が終了コード ${test_code} で落ちた（$(grep -m1 -E '^error|FAILED' "${d}/test.log" || true)）"
  fail=1
fi

bad="$(grep 'test result:' "${d}/test.log" | grep -v ' 0 failed' | head -n 1 || true)"
if [ -n "${bad}" ]; then
  echo "NG: 0 failed でない test result: の行がある（${bad}）"
  fail=1
fi

if ! cmp -s Daihon/Cargo.lock "${d}/Cargo.lock.orig"; then
  echo "NG: Daihon/Cargo.lock が写しと中身が違う"
  fail=1
fi

exit "${fail}"
