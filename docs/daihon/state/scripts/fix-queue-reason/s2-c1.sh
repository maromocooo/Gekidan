#!/usr/bin/env bash
# daihon-check: fix-queue-reason/s2-c1
# def-hash: sha256:0a8703de7e8948c7d2ba460864f07d8969039dcbb059c39b3fb7288508c754bb
# Daihon/docs/scenario-format.md の 18.7 に reason・build・failing と、build の項目が外れる時が書いてあるか確かめる
set -u

f="Daihon/docs/scenario-format.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
sec="${d}/sec.md"

awk 'BEGIN{f=0} /^### 18\.7/{f=1; print; next} f && /^### /{exit} f{print}' "${f}" > "${sec}"

if [ ! -s "${sec}" ]; then
  echo "NG: ### 18.7 で始まる見出しが無い"
  exit 1
fi

rc=0
for w in reason build failing; do
  if ! grep -q -- "${w}" "${sec}"; then
    echo "NG: 18.7 の範囲に ${w} が無い"
    rc=1
  fi
done

if ! grep -- "build" "${sec}" | grep -q -e "通った" -e "人の確認待ち"; then
  echo "NG: 18.7 の build を含む行に「通った」も「人の確認待ち」も無い"
  rc=1
fi

exit "${rc}"
