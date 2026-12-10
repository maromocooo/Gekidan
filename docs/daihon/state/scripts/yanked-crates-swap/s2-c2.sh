#!/usr/bin/env bash
# daihon-check: yanked-crates-swap/s2-c2
# def-hash: sha256:0714f0f38e64146b8ae4469d3022dc3b4e93beeebf52284377f876ac92eeef59
# Sakka で cargo build / cargo test を --offline --locked で走らせ、
# どちらも 0 で終わり、test result の行がどれも 0 failed で、Cargo.lock が変わらないことを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため、この環境では確かめられない" >&2
  exit 77
fi

if [ ! -f "Sakka/Cargo.lock" ]; then
  echo "NG: Sakka/Cargo.lock が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp "Sakka/Cargo.lock" "${d}/Cargo.lock.orig"

fail=0

( cd Sakka && cargo build --offline --locked ) >"${d}/build.log" 2>&1
bcode=$?
if [ "${bcode}" -ne 0 ]; then
  tail -n 20 "${d}/build.log" >&2
  echo "NG: cargo build --offline --locked が終了コード ${bcode} で落ちた"
  fail=1
fi

( cd Sakka && cargo test --offline --locked ) >"${d}/test.log" 2>&1
tcode=$?
if [ "${tcode}" -ne 0 ]; then
  tail -n 30 "${d}/test.log" >&2
  echo "NG: cargo test --offline --locked が終了コード ${tcode} で落ちた"
  fail=1
fi

bad="$(grep 'test result:' "${d}/test.log" | grep -v ' 0 failed' || true)"
if [ -n "${bad}" ]; then
  echo "${bad}" >&2
  first="$(printf '%s\n' "${bad}" | head -n 1)"
  echo "NG: 0 failed でない test result の行がある: ${first}"
  fail=1
fi

if ! cmp -s "Sakka/Cargo.lock" "${d}/Cargo.lock.orig"; then
  echo "NG: Sakka/Cargo.lock が写しと中身が違う（書き換えられた）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
