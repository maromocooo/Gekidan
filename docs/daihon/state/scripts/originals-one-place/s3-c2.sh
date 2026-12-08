#!/usr/bin/env bash
# daihon-check: originals-one-place/s3-c2
# def-hash: sha256:cfa875e66316f0312cb3223c1b260bcc1417d5d1521a03cd2f1ef25766e3bca9
# Kantoku をネットなし・Cargo.lock 固定でビルドし、kantoku-core の確かめが落ちず、Cargo.lock が変わらないことを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため、この環境では実行できない"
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
bcode=$?
if [ "${bcode}" -ne 0 ]; then
  tail -n 30 "${d}/build.log"
  echo "NG: cargo build --workspace --offline --locked が終了コード ${bcode} で終わった"
  fail=1
fi

( cd Kantoku && cargo test -p kantoku-core --offline --locked ) >"${d}/test.log" 2>&1
tcode=$?
if [ "${tcode}" -ne 0 ]; then
  tail -n 40 "${d}/test.log"
  echo "NG: cargo test -p kantoku-core --offline --locked が終了コード ${tcode} で終わった"
  fail=1
fi

cat "${d}/build.log" "${d}/test.log" | grep 'test result:' >"${d}/results.txt"
bad="$(grep -v ' 0 failed' "${d}/results.txt" || true)"
if [ -n "${bad}" ]; then
  echo "${bad}"
  echo "NG: 0 failed でない test result: の行がある"
  fail=1
fi

if ! cmp -s "${d}/Cargo.lock.orig" Kantoku/Cargo.lock; then
  echo "NG: Kantoku/Cargo.lock の中身が写しと違う（ビルドかテストで書き換わった）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: build と test が 0 で終わり、test result: はどれも 0 failed、Cargo.lock は変わらない"
exit 0
