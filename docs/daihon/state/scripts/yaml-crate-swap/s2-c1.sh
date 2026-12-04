#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s2-c1
# def-hash: sha256:88b7577cdb50279232531b28cd8a4a40ec976d3428b4549b2d8974fe52c87e83
# Daihon で cargo build と cargo test（--workspace --offline --locked）を走らせ、
# どちらも終了コード 0 で、どの "test result:" の行も "0 failed" かを確かめる。
set -u
export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "SKIP: cargo が見つからない"
  exit 77
fi
if [ ! -f Daihon/Cargo.toml ]; then
  echo "SKIP: Daihon/Cargo.toml が無い"
  exit 77
fi
d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

(cd Daihon && cargo build --workspace --offline --locked) >"${d}/build.log" 2>&1
build_code=$?
(cd Daihon && cargo test --workspace --offline --locked) >"${d}/test.log" 2>&1
test_code=$?

ng=0
if [ "${build_code}" -ne 0 ]; then
  echo "NG: cargo build の終了コードが ${build_code}"
  tail -n 20 "${d}/build.log"
  ng=1
fi
if [ "${test_code}" -ne 0 ]; then
  echo "NG: cargo test の終了コードが ${test_code}"
  ng=1
fi
bad="$(grep -h 'test result:' "${d}/build.log" "${d}/test.log" | grep -v ' 0 failed' || true)"
if [ -n "${bad}" ]; then
  echo "NG: 0 failed でない test result: の行がある"
  echo "${bad}"
  grep -E -e '^test .* FAILED$' -e 'panicked at' "${d}/test.log" | head -n 20
  ng=1
fi
if [ "${ng}" -ne 0 ]; then
  exit 1
fi
n="$(grep -c 'test result:' "${d}/test.log" || true)"
echo "OK: build と test がどちらも終了コード 0、test result: の行 ${n} 本はどれも 0 failed"
exit 0
