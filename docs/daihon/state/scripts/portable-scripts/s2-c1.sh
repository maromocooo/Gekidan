#!/usr/bin/env bash
# daihon-check: portable-scripts/s2-c1
# def-hash: sha256:e43f9afae044dd4c00c55096bcca1fdabed298f7c9ffcc626651bc8db28ec48c
# 操作: grep -rn 'textutil' docs/daihon/scenarios docs/daihon/state/scripts
# 期待: 何も出ず、終了コードが 1
# カレントディレクトリはリポジトリのルート（チェックの文の ~/Gekidan にあたる）。

if [ ! -d docs/daihon/scenarios ] || [ ! -d docs/daihon/state/scripts ]; then
  echo "NG: docs/daihon/scenarios か docs/daihon/state/scripts が無い（リポジトリのルートで走っていない）"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

grep -rn 'textutil' docs/daihon/scenarios docs/daihon/state/scripts > "${d}/out.txt" 2> "${d}/err.txt"
code=$?

if [ -s "${d}/out.txt" ] || [ -s "${d}/err.txt" ]; then
  n="$(wc -l < "${d}/out.txt" | tr -d ' ')"
  first="$(head -n 1 "${d}/out.txt" "${d}/err.txt" 2>/dev/null | grep -v '^==>' | grep -v '^$' | head -n 1)"
  echo "NG: grep が何か出した（${n} 行、終了コード ${code}。最初の行: ${first}）"
  exit 1
fi

if [ "${code}" -ne 1 ]; then
  echo "NG: grep の終了コードが 1 でなく ${code}"
  exit 1
fi

echo "OK: textutil は台本のチェックの文にも再実行用スクリプトにも無い（出力なし、終了コード 1）"
exit 0
