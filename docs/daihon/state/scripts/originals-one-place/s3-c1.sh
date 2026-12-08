#!/usr/bin/env bash
# daihon-check: originals-one-place/s3-c1
# def-hash: sha256:0714f0f38e64146b8ae4469d3022dc3b4e93beeebf52284377f876ac92eeef59
# Sakka/Cargo.lock を写してから、Sakka で cargo build / cargo test を --offline --locked で走らせ、
# どちらも 0 で終わり、test result: の行がどれも 0 failed で、Cargo.lock が写しと同じことを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が無いので、この環境では実行できない"
  exit 77
fi
if [ ! -f Sakka/Cargo.lock ]; then
  echo "NG: Sakka/Cargo.lock が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp Sakka/Cargo.lock "${d}/Cargo.lock.orig"

ng=0

(cd Sakka && cargo build --offline --locked) >"${d}/build.log" 2>&1
build_code=$?
if [ "${build_code}" -ne 0 ]; then
  tail -n 30 "${d}/build.log"
  echo "NG: cargo build --offline --locked が終了コード ${build_code} で終わった"
  ng=1
fi

(cd Sakka && cargo test --offline --locked) >"${d}/test.log" 2>&1
test_code=$?
if [ "${test_code}" -ne 0 ]; then
  tail -n 40 "${d}/test.log"
  echo "NG: cargo test --offline --locked が終了コード ${test_code} で終わった"
  ng=1
fi

bad="$(grep 'test result:' "${d}/test.log" | grep -v ' 0 failed' || true)"
if [ -n "${bad}" ]; then
  echo "${bad}"
  echo "NG: 0 failed でない test result: の行がある"
  ng=1
fi

if ! cmp -s "${d}/Cargo.lock.orig" Sakka/Cargo.lock; then
  diff "${d}/Cargo.lock.orig" Sakka/Cargo.lock | head -n 20
  echo "NG: Sakka/Cargo.lock が写しと中身が違う"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
grep 'test result:' "${d}/test.log"
echo "OK: build と test が 0 で終わり、test result: はどれも 0 failed、Cargo.lock は変わらない"
exit 0
