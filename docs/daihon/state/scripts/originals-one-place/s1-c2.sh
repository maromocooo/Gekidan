#!/usr/bin/env bash
# daihon-check: originals-one-place/s1-c2
# def-hash: sha256:f5a162ba043ff1545719064d20c804af2dd34a68a19585524479471e9fae3a22
# Kantoku が自分で SHA-256 を計算せず、sha2 に依存せず、Daihon の OriginalsStamp::capture を使うことを確かめる。

fail=0

own_out="$(grep -rn -w -e 'sha2' -e 'Sha256' Kantoku/crates/kantoku-core/src)"
own=$?
if [ "${own}" -ne 1 ] || [ -n "${own_out}" ]; then
  echo "${own_out}"
  echo "NG: kantoku-core のソースに sha2 / Sha256 がある（own=${own}）"
  fail=1
fi

dep_out="$(grep -n -w 'sha2' Kantoku/Cargo.toml Kantoku/crates/*/Cargo.toml Kantoku/src-tauri/Cargo.toml)"
dep=$?
if [ "${dep}" -ne 1 ] || [ -n "${dep_out}" ]; then
  echo "${dep_out}"
  echo "NG: Kantoku の Cargo.toml に sha2 の依存がある（dep=${dep}）"
  fail=1
fi

use_out="$(grep -rn 'OriginalsStamp::capture' Kantoku/crates/kantoku-core/src)"
use=$?
if [ "${use}" -ne 0 ] || [ -z "${use_out}" ]; then
  echo "NG: kantoku-core のソースに OriginalsStamp::capture が無い（use=${use}）"
  fail=1
fi

echo "own=${own} dep=${dep} use=${use}"
exit "${fail}"
