#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s1-c3
# def-hash: sha256:9851c6a165f7ecf0e867f56a0c270f0ce4680be4dfd98eea958b8882ca87a1be
# 期待: Daihon/crates/daihon-core/README.md に serde_yml の文字がどこにも出てこない
set -u
f="Daihon/crates/daihon-core/README.md"
if [ ! -f "${f}" ]; then
  echo "README が見つからない: ${f}" >&2
  exit 1
fi
if grep -n -F 'serde_yml' "${f}"; then
  echo "落ちた: ${f} に serde_yml が残っている" >&2
  exit 1
fi
echo "通った: ${f} に serde_yml は出てこない"
exit 0
