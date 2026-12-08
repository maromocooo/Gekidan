#!/usr/bin/env bash
# daihon-check: skill-os-rule/s1-c1
# def-hash: sha256:6d069ab22bb75d292149ce917b4e1bf163ae4e17b14c9548a170c1564bffb644
# Sakka のスキルの 5 章に、「OS に依存」と「77」をどちらも含む行があるかを確かめる。
set -u

f="Sakka/skills/sakka/SKILL.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# `## 5.` で始まる見出しから、次の `## ` 見出しの前まで
awk '/^## /{ins = (index($0, "## 5.") == 1)} ins' "${f}" > "${d}/sec5.txt"

if [ ! -s "${d}/sec5.txt" ]; then
  echo "NG: ${f} に「## 5.」で始まる見出しの節が無い"
  exit 1
fi

if grep -F 'OS に依存' "${d}/sec5.txt" | grep -qF '77'; then
  exit 0
fi

echo "NG: ${f} の 5 章に、「OS に依存」と「77」をどちらも含む行が無い"
exit 1
