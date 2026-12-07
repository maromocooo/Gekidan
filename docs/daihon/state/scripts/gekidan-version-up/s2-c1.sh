#!/usr/bin/env bash
# daihon-check: gekidan-version-up/s2-c1
# def-hash: sha256:d6c1d24eba22e2647fed48fbb888e27e9db08170b0800e8cbd040c35bc8f3fe3
# gekidan/Cargo.lock を写してから cargo metadata --locked --offline を実行し、
# 終了コードが 0 で、Cargo.lock が写しと同じ中身のままかを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため、この環境では実行できない"
  exit 77
fi

if [ ! -f gekidan/Cargo.lock ]; then
  echo "NG: gekidan/Cargo.lock がない"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp gekidan/Cargo.lock "${d}/Cargo.lock.orig"

(cd gekidan && cargo metadata --locked --offline --format-version 1 > /dev/null 2> "${d}/err.txt")
code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  first="$(grep -v '^[[:space:]]*$' "${d}/err.txt" | head -n 1)"
  echo "NG: cargo metadata --locked --offline の終了コードが ${code}（${first}）"
  fail=1
fi

if ! cmp -s gekidan/Cargo.lock "${d}/Cargo.lock.orig"; then
  echo "NG: gekidan/Cargo.lock が写しと中身が違う（書き換えられた）"
  cp "${d}/Cargo.lock.orig" gekidan/Cargo.lock
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
