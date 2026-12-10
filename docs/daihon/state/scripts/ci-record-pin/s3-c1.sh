#!/usr/bin/env bash
# daihon-check: ci-record-pin/s3-c1
# def-hash: sha256:0714f0f38e64146b8ae4469d3022dc3b4e93beeebf52284377f876ac92eeef59
# Sakka が Cargo.lock を書き換えずにネットなしでビルド・テストできることを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないので確かめられない" >&2
  exit 77
fi
if [ ! -f Sakka/Cargo.lock ]; then
  echo "NG: Sakka/Cargo.lock が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp Sakka/Cargo.lock "${d}/Cargo.lock.orig" || { echo "NG: Sakka/Cargo.lock を写せない"; exit 1; }

fail=0

(cd Sakka && cargo build --offline --locked) >"${d}/build.log" 2>&1
bcode=$?
if [ "${bcode}" -ne 0 ]; then
  echo "NG: cargo build --offline --locked の終了コードが ${bcode}（$(grep -m1 -E '^error' "${d}/build.log")）"
  fail=1
fi

(cd Sakka && cargo test --offline --locked) >"${d}/test.log" 2>&1
tcode=$?
if [ "${tcode}" -ne 0 ]; then
  echo "NG: cargo test --offline --locked の終了コードが ${tcode}（$(grep -m1 -E '^error|FAILED|failed' "${d}/test.log")）"
  fail=1
fi

bad="$(cat "${d}/build.log" "${d}/test.log" | grep 'test result:' | grep -v ' 0 failed' | head -n 1)"
if [ -n "${bad}" ]; then
  echo "NG: 0 failed でない test result: の行がある: ${bad}"
  fail=1
fi

if ! cmp -s "${d}/Cargo.lock.orig" Sakka/Cargo.lock; then
  echo "NG: Sakka/Cargo.lock が写しと中身が違う（書き換えられた）"
  fail=1
fi

exit "${fail}"
