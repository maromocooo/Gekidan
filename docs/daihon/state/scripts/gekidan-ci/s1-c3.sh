#!/usr/bin/env bash
# daihon-check: gekidan-ci/s1-c3
# def-hash: sha256:18f2217870300163a4a6f4e71cd8c1965b33ec498368079f6f3874748484c53b
# gekidan のクレートを --locked でビルドし、テストを走らせる（ターゲットは毎回新しい一時フォルダ）。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため、この環境では実行できない"
  exit 77
fi

if [ ! -f gekidan/Cargo.toml ]; then
  echo "NG: gekidan/Cargo.toml が無い"
  exit 1
fi

T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

cd gekidan || { echo "NG: gekidan に移れない"; exit 1; }

CARGO_TARGET_DIR="${T}" cargo build --locked > "${T}/build.txt" 2>&1
build=$?
echo "build=${build}"

CARGO_TARGET_DIR="${T}" cargo test --locked > "${T}/test.txt" 2>&1
test_code=$?
echo "test=${test_code}"

fail=0
if [ "${build}" -ne 0 ]; then
  tail -n 20 "${T}/build.txt"
  echo "NG: cargo build --locked の終了コードが 0 でない（build=${build}）"
  fail=1
fi
if [ "${test_code}" -ne 0 ]; then
  tail -n 30 "${T}/test.txt"
  echo "NG: cargo test --locked の終了コードが 0 でない（test=${test_code}）"
  fail=1
fi

ok_lines="$(grep -c 'test result: ok' "${T}/test.txt" || true)"
if [ "${ok_lines:-0}" -lt 1 ]; then
  echo "NG: test.txt に test result: ok の行が無い"
  fail=1
fi

if grep -q 'FAILED' "${T}/test.txt"; then
  grep 'FAILED' "${T}/test.txt" | head -n 5
  echo "NG: test.txt に FAILED の行がある"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: build=0、test=0、test result: ok が ${ok_lines} 行、FAILED なし"
exit 0
