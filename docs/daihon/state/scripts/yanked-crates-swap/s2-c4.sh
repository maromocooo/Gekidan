#!/usr/bin/env bash
# daihon-check: yanked-crates-swap/s2-c4
# def-hash: sha256:543a3e738eed6300f6ac70976bafd84c4f0b7fe20db7da01d96837dfd95ed6b7
# gekidan で cargo build / cargo test を --offline --locked で（ターゲットは一時フォルダに置いて）走らせ、
# どちらも 0 で終わり、出力に test result: ok の行があり FAILED の行が無く、Cargo.lock が変わらないことを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため、この環境では確かめられない" >&2
  exit 77
fi

if [ ! -f "gekidan/Cargo.lock" ]; then
  echo "NG: gekidan/Cargo.lock が無い"
  exit 1
fi

T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

cp "gekidan/Cargo.lock" "${T}/Cargo.lock.orig"

fail=0

( cd gekidan && CARGO_TARGET_DIR="${T}/target" cargo build --offline --locked ) >"${T}/build.log" 2>&1
bcode=$?
if [ "${bcode}" -ne 0 ]; then
  tail -n 20 "${T}/build.log" >&2
  echo "NG: cargo build --offline --locked が終了コード ${bcode} で落ちた"
  fail=1
fi

( cd gekidan && CARGO_TARGET_DIR="${T}/target" cargo test --offline --locked ) >"${T}/test.log" 2>&1
tcode=$?
if [ "${tcode}" -ne 0 ]; then
  tail -n 30 "${T}/test.log" >&2
  echo "NG: cargo test --offline --locked が終了コード ${tcode} で落ちた"
  fail=1
fi

cat "${T}/build.log" "${T}/test.log" >"${T}/all.log"

if ! grep -q 'test result: ok' "${T}/all.log"; then
  echo "NG: 出力に test result: ok の行が無い"
  fail=1
fi

failed_line="$(grep 'FAILED' "${T}/all.log" | head -n 1 || true)"
if [ -n "${failed_line}" ]; then
  echo "NG: 出力に FAILED の行がある: ${failed_line}"
  fail=1
fi

if ! cmp -s "gekidan/Cargo.lock" "${T}/Cargo.lock.orig"; then
  echo "NG: gekidan/Cargo.lock が写しと中身が違う（書き換えられた）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
