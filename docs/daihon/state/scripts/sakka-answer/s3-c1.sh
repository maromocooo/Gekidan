#!/usr/bin/env bash
# daihon-check: sakka-answer/s3-c1
# def-hash: sha256:a99fc17ebcb4a76335d808b51f8abab7f20ac721bfb9eb6973c56fae30e14921
# 操作: grep -n '代理' Sakka/skills/sakka/SKILL.md
# 期待: 出力に、「答え」と「メモ」をどちらも含む行が 1 行以上ある

f="Sakka/skills/sakka/SKILL.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

out="$(grep -n '代理' "${f}")"
code=$?
if [ "${code}" -ne 0 ] || [ -z "${out}" ]; then
  echo "NG: grep -n '代理' の出力が空（終了コード ${code}）"
  exit 1
fi

matched="$(printf '%s\n' "${out}" | grep '答え' | grep 'メモ')"
if [ -z "${matched}" ]; then
  echo "NG: grep -n '代理' の出力に「答え」と「メモ」をどちらも含む行が無い"
  exit 1
fi

echo "OK: ${matched}"
exit 0
