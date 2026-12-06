#!/usr/bin/env bash
# daihon-check: dev-everywhere/s3-c1
# def-hash: sha256:112414e0c97a768f93ec13631d09990432e12b01159ccb01aa6cb98777cfc893
# リポジトリのルートで cmp CLAUDE.md AGENTS.md を実行し、終了コード 0（同じ中身）を確かめる。

if ! command -v cmp >/dev/null 2>&1; then
  echo "cmp が見つからない"
  exit 77
fi

out="$(cmp CLAUDE.md AGENTS.md 2>&1)"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: cmp CLAUDE.md AGENTS.md の終了コードが 0 ではなく ${code}（${out}）"
  exit 1
fi
exit 0
