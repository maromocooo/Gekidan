#!/usr/bin/env bash
# daihon-check: sakka-in-agent/s4-c1
# def-hash: sha256:d2dc42e1d91257cee23c8ad8cb6caf3f200ec0a5e09aab42ebb82dd688d8e658
# SKILL.md に「個人の情報」の行があり、そのうちの 1 行に メモ・名前・連絡先・メール があるか確かめる。

f="Sakka/skills/sakka/SKILL.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

out="$(grep -n '個人の情報' "${f}")"
if [ -z "${out}" ]; then
  echo "NG: ${f} に「個人の情報」を含む行が無い"
  exit 1
fi

hit="$(printf '%s\n' "${out}" | grep 'メモ' | grep '名前' | grep '連絡先' | grep 'メール')"
if [ -z "${hit}" ]; then
  echo "NG: 「個人の情報」の行のどれにも メモ・名前・連絡先・メール がそろっていない"
  exit 1
fi

echo "OK: ${hit}"
exit 0
