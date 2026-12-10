#!/usr/bin/env bash
# daihon-check: ci-record-pin/s3-c2
# def-hash: sha256:cfa875e66316f0312cb3223c1b260bcc1417d5d1521a03cd2f1ef25766e3bca9
# Kantoku がデスクトップのアプリを含めて Cargo.lock を書き換えずにネットなしでビルドでき、
# kantoku-core の確かめが落ちないことを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないので確かめられない" >&2
  exit 77
fi
if [ ! -f Kantoku/Cargo.lock ]; then
  echo "NG: Kantoku/Cargo.lock が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp Kantoku/Cargo.lock "${d}/Cargo.lock.orig" || { echo "NG: Kantoku/Cargo.lock を写せない"; exit 1; }

fail=0

(cd Kantoku && cargo build --workspace --offline --locked) >"${d}/build.log" 2>&1
bcode=$?
if [ "${bcode}" -ne 0 ]; then
  echo "NG: cargo build --workspace --offline --locked の終了コードが ${bcode}（$(grep -m1 -E '^error' "${d}/build.log")）"
  fail=1
fi

(cd Kantoku && cargo test -p kantoku-core --offline --locked) >"${d}/test.log" 2>&1
tcode=$?
if [ "${tcode}" -ne 0 ]; then
  echo "NG: cargo test -p kantoku-core --offline --locked の終了コードが ${tcode}（$(grep -m1 -E '^error|FAILED|failed' "${d}/test.log")）"
  fail=1
fi

bad="$(cat "${d}/build.log" "${d}/test.log" | grep 'test result:' | grep -v ' 0 failed' | head -n 1)"
if [ -n "${bad}" ]; then
  echo "NG: 0 failed でない test result: の行がある: ${bad}"
  fail=1
fi

if ! cmp -s "${d}/Cargo.lock.orig" Kantoku/Cargo.lock; then
  echo "NG: Kantoku/Cargo.lock が写しと中身が違う（書き換えられた）"
  fail=1
fi

exit "${fail}"
