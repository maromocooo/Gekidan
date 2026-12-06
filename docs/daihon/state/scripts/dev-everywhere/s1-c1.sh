#!/usr/bin/env bash
# daihon-check: dev-everywhere/s1-c1
# def-hash: sha256:61900d9eca5e614748843bfcadda05b30f7d66353257a991c66ea4800d1b185f
# 4 つのリポジトリ（. Daihon Kantoku Sakka）で origin/dev が 40 桁の 16 進数に解決できるかを確かめる。

command -v git >/dev/null 2>&1 || { echo "git が無い"; exit 77; }

fail=0
for r in . Daihon Kantoku Sakka; do
  out="$(git -C "${r}" rev-parse --verify --quiet origin/dev 2>/dev/null)"
  code=$?
  if [ "${code}" -ne 0 ]; then
    echo "NG: ${r} で git rev-parse --verify --quiet origin/dev の終了コードが ${code}"
    fail=1
    continue
  fi
  if ! [[ "${out}" =~ ^[0-9a-fA-F]{40}$ ]]; then
    echo "NG: ${r} の出力が 40 桁の 16 進数の 1 行ではない: ${out}"
    fail=1
    continue
  fi
  echo "OK: ${r} origin/dev = ${out}"
done

exit "${fail}"
