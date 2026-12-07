#!/usr/bin/env bash
# daihon-check: serde-json-pin/s2-c2
# def-hash: sha256:cfa875e66316f0312cb3223c1b260bcc1417d5d1521a03cd2f1ef25766e3bca9
# Kantoku の Cargo.lock を写してから、ネットなしで workspace の build と kantoku-core の test を走らせ、
# どちらも終了コード 0・どの test result: の行も 0 failed・Cargo.lock が写しと同じことを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないので、この環境では実行できない"
  exit 77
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
  tail -n 30 "${d}/build.log"
  echo "NG: cargo build --workspace --offline --locked が終了コード ${build_code} で落ちた"
  fail=1
fi

( cd Kantoku && cargo test -p kantoku-core --offline --locked ) >"${d}/test.log" 2>&1
test_code=$?
if [ "${test_code}" -ne 0 ]; then
  tail -n 30 "${d}/test.log"
  echo "NG: cargo test -p kantoku-core --offline --locked が終了コード ${test_code} で落ちた"
  fail=1
fi

bad="$(grep 'test result:' "${d}/build.log" "${d}/test.log" | grep -v ' 0 failed' || true)"
if [ -n "${bad}" ]; then
  echo "${bad}"
  echo "NG: 0 failed でない test result: の行がある"
  fail=1
fi

if ! cmp -s "${d}/Cargo.lock.orig" Kantoku/Cargo.lock; then
  echo "NG: Kantoku/Cargo.lock が写しと中身が違う（書き換えられた）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi

n="$(grep -c 'test result:' "${d}/test.log" || true)"
echo "OK: build と test が終了コード 0、test result: の行 ${n} 本はどれも 0 failed、Cargo.lock は写しと同じ"
exit 0
