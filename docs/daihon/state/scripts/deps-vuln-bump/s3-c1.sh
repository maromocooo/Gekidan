#!/usr/bin/env bash
# daihon-check: deps-vuln-bump/s3-c1
# def-hash: sha256:b0f579705ad82aabfb5906d8008ea03d9d4638dedff7f09791fc46b8bb932d17
# Kantoku のフォルダで cargo build --workspace と cargo test -p kantoku-core を
# ネットワークなし・Cargo.lock 固定で走らせ、どちらも終了コード 0 で、
# 出力のどの「test result:」の行も「0 failed」であることを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからない" >&2
  exit 77
fi
if [ ! -f "Kantoku/Cargo.toml" ]; then
  echo "Kantoku/Cargo.toml が見つからない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

(cd Kantoku && cargo build --workspace --offline --locked) >"${d}/build.log" 2>&1
build_code=$?
if [ "${build_code}" -ne 0 ]; then
  tail -n 40 "${d}/build.log" >&2
  echo "cargo build の終了コードが ${build_code}" >&2
  exit 1
fi

(cd Kantoku && cargo test -p kantoku-core --offline --locked) >"${d}/test.log" 2>&1
test_code=$?
if [ "${test_code}" -ne 0 ]; then
  tail -n 60 "${d}/test.log" >&2
  echo "cargo test の終了コードが ${test_code}" >&2
  exit 1
fi

cat "${d}/build.log" "${d}/test.log" | grep 'test result:' >"${d}/results.txt" || true
bad="$(grep -v -E '(^|[^0-9])0 failed' "${d}/results.txt" || true)"
if [ -n "${bad}" ]; then
  echo "0 failed でない test result: の行がある:" >&2
  echo "${bad}" >&2
  exit 1
fi

n="$(wc -l <"${d}/results.txt" | tr -d ' ')"
echo "build と test はどちらも終了コード 0。test result: の行 ${n} 本がすべて 0 failed"
exit 0
