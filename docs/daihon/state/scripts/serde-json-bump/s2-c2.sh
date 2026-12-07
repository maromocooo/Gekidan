#!/usr/bin/env bash
# daihon-check: serde-json-bump/s2-c2
# def-hash: sha256:543a3e738eed6300f6ac70976bafd84c4f0b7fe20db7da01d96837dfd95ed6b7
# gekidan を、Cargo.lock を書き換えずにネットなしでビルド・テストできるかを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため実行できない"
  exit 77
fi
if [ ! -f gekidan/Cargo.lock ]; then
  echo "NG: gekidan/Cargo.lock が無い"
  exit 1
fi

T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

cp gekidan/Cargo.lock "${T}/Cargo.lock.orig"
root="$(pwd)"
fail=0

cd gekidan || { echo "NG: gekidan に入れない"; exit 1; }

CARGO_TARGET_DIR="${T}/target" cargo build --offline --locked >"${T}/build.log" 2>&1
build_code=$?
if [ "${build_code}" -ne 0 ]; then
  echo "NG: cargo build --offline --locked が終了コード ${build_code} で落ちた"
  tail -n 20 "${T}/build.log"
  fail=1
fi

CARGO_TARGET_DIR="${T}/target" cargo test --offline --locked >"${T}/test.log" 2>&1
test_code=$?
if [ "${test_code}" -ne 0 ]; then
  echo "NG: cargo test --offline --locked が終了コード ${test_code} で落ちた"
  tail -n 30 "${T}/test.log"
  fail=1
fi

cat "${T}/build.log" "${T}/test.log" >"${T}/all.log"
if ! grep -q 'test result: ok' "${T}/all.log"; then
  echo "NG: 出力に test result: ok の行が無い"
  fail=1
fi
if grep -q 'FAILED' "${T}/all.log"; then
  echo "NG: 出力に FAILED を含む行がある: $(grep -m1 'FAILED' "${T}/all.log")"
  fail=1
fi

cd "${root}" || exit 1
if ! cmp -s gekidan/Cargo.lock "${T}/Cargo.lock.orig"; then
  echo "NG: gekidan/Cargo.lock が写しと違う（書き換わった）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
grep 'test result:' "${T}/test.log"
echo "OK: build と test が終了コード 0、Cargo.lock は変わらない"
exit 0
