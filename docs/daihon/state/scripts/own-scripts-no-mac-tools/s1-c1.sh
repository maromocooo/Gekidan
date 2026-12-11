#!/usr/bin/env bash
# daihon-check: own-scripts-no-mac-tools/s1-c1
# def-hash: sha256:63c97f26f56163f222f6159734f0aeba97b1f98e89677cfd56eb88d594e9e99f
# browser-view.md のチェックの行（`- [auto]` か `- [manual` で始まる行）に textutil が出てこないことを確かめる。
set -u

f="docs/daihon/scenarios/browser-view.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が見つからない"
  exit 1
fi

hits="$(grep -E '^- \[(auto\]|manual)' "${f}" | grep -F 'textutil' || true)"
if [ -n "${hits}" ]; then
  n="$(printf '%s\n' "${hits}" | wc -l | tr -d ' ')"
  ids="$(printf '%s\n' "${hits}" | sed -E 's/^- \[[^]]*\] ([^:]*):.*/\1/' | tr '\n' ' ')"
  echo "NG: browser-view のチェックの行に textutil が ${n} 行ある（${ids% }）"
  exit 1
fi

exit 0
