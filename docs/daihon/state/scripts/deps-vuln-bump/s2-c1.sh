#!/usr/bin/env bash
# daihon-check: deps-vuln-bump/s2-c1
# def-hash: sha256:88b7577cdb50279232531b28cd8a4a40ec976d3428b4549b2d8974fe52c87e83
# Daihon のフォルダで cargo build と cargo test（--workspace --offline --locked）を実行し、
# どちらも終了コード 0 で、どの `test result:` の行も `0 failed` であることを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからない" >&2
  exit 77
fi
if [ ! -f Daihon/Cargo.toml ]; then
  echo "Daihon/Cargo.toml が無い" >&2
  exit 1
fi

# 見張り役から受け継いだ DAIHON_INTERNAL_RUN=1 があると、移ったコマンドの案内が
# 終了コード 0 になり、ふだんの端末とは違う結果になるので、ふだんの環境にそろえる。
unset DAIHON_INTERNAL_RUN

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

(cd Daihon && cargo build --workspace --offline --locked) >"${d}/build.log" 2>&1
build_code=$?
if [ "${build_code}" -ne 0 ]; then
  tail -n 30 "${d}/build.log" >&2
  echo "cargo build の終了コードが ${build_code}" >&2
  fail=1
fi

(cd Daihon && cargo test --workspace --offline --locked) >"${d}/test.log" 2>&1
test_code=$?
if [ "${test_code}" -ne 0 ]; then
  tail -n 40 "${d}/test.log" >&2
  echo "cargo test の終了コードが ${test_code}" >&2
  fail=1
fi

bad="$(grep 'test result:' "${d}/test.log" | grep -v '[^0-9]0 failed' || true)"
if [ -n "${bad}" ]; then
  echo "0 failed でない test result: の行がある:" >&2
  echo "${bad}" >&2
  fail=1
fi

count="$(grep -c 'test result:' "${d}/test.log" || true)"
echo "build=${build_code} test=${test_code} test_result_lines=${count}"
exit "${fail}"
