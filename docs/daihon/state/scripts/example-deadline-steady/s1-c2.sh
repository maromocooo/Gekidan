#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s1-c2
# def-hash: sha256:16ad5d2d721f84e0271cd944ea5ea6da557a79aa0e652751a6d5891d2bdbbeae
# Kantoku と Sakka の cargo test --locked が通り、FAILED の行が無く、
# Kantoku の出力に spike_run_records_no_go_with_evidence_a_finding_and_a_notice ... ok がある。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからない" >&2
  exit 77
fi
if [ ! -f Kantoku/Cargo.toml ] || [ ! -f Sakka/Cargo.toml ]; then
  echo "NG: Kantoku/ か Sakka/ の Cargo.toml が無い"
  exit 1
fi

T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

(cd Kantoku && CARGO_TARGET_DIR="${T}/k" cargo test --locked > "${T}/kantoku-test.txt" 2>&1)
kcode=$?
(cd Sakka && CARGO_TARGET_DIR="${T}/s" cargo test --locked > "${T}/sakka-test.txt" 2>&1)
scode=$?
echo "kantoku=${kcode}"
echo "sakka=${scode}"

fail=0
if [ "${kcode}" -ne 0 ]; then
  echo "NG: Kantoku の cargo test --locked が終了コード ${kcode} で終わった"
  fail=1
fi
if [ "${scode}" -ne 0 ]; then
  echo "NG: Sakka の cargo test --locked が終了コード ${scode} で終わった"
  fail=1
fi
if grep -q 'FAILED' "${T}/kantoku-test.txt"; then
  first="$(grep -m1 'FAILED' "${T}/kantoku-test.txt")"
  echo "NG: Kantoku のテスト出力に FAILED の行がある: ${first}"
  fail=1
fi
if grep -q 'FAILED' "${T}/sakka-test.txt"; then
  first="$(grep -m1 'FAILED' "${T}/sakka-test.txt")"
  echo "NG: Sakka のテスト出力に FAILED の行がある: ${first}"
  fail=1
fi
if ! grep -q 'spike_run_records_no_go_with_evidence_a_finding_and_a_notice \.\.\. ok' "${T}/kantoku-test.txt"; then
  echo "NG: Kantoku のテスト出力に spike_run_records_no_go_with_evidence_a_finding_and_a_notice ... ok の行が無い"
  fail=1
fi

exit "${fail}"
