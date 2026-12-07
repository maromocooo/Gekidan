#!/usr/bin/env bash
# daihon-check: serde-json-bump/s2-c1
# def-hash: sha256:3d07f7dc927691ff713b3a04b5f75e8db7581cd1c1553d3a44e5eb81ba5c933d
# Daihon を Cargo.lock を書き換えずにネットなしでビルド・テストできることを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため、この環境では実行できない"
  exit 77
fi
if [ ! -f Daihon/Cargo.lock ]; then
  echo "NG: Daihon/Cargo.lock が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
cp Daihon/Cargo.lock "${d}/Cargo.lock.orig"

ng=0

(cd Daihon && cargo build --workspace --offline --locked) >"${d}/build.log" 2>&1
build_code=$?
if [ "${build_code}" -ne 0 ]; then
  tail -n 30 "${d}/build.log"
  echo "NG: cargo build --workspace --offline --locked が終了コード ${build_code} で終わった"
  ng=1
fi

(cd Daihon && cargo test --workspace --offline --locked) >"${d}/test.log" 2>&1
test_code=$?
if [ "${test_code}" -ne 0 ]; then
  grep -E 'test result:|FAILED|panicked|error' "${d}/test.log" | tail -n 30
  echo "NG: cargo test --workspace --offline --locked が終了コード ${test_code} で終わった"
  ng=1
fi

bad="$(grep -E 'test result:' "${d}/build.log" "${d}/test.log" | grep -v -E '(^|[^0-9])0 failed' || true)"
if [ -n "${bad}" ]; then
  echo "${bad}"
  echo "NG: 0 failed でない test result: の行がある"
  ng=1
fi

if ! cmp -s "${d}/Cargo.lock.orig" Daihon/Cargo.lock; then
  echo "NG: Daihon/Cargo.lock が写しと中身が違う（書き換えられた）"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: build と test が終了コード 0、test result: はどれも 0 failed、Cargo.lock は写しと同じ"
exit 0
