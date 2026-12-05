#!/usr/bin/env bash
# daihon-check: skill-ask-example/s1-c1
# def-hash: sha256:50b7182f3abb104c450b2cc5d6d2df8616f090c127054751ae8996111791d4ad
# Sakka/skills/sakka/SKILL.md の 8 章と 4.1 の節を読み、決まった語を含む行があるか確かめる。
set -u

f="Sakka/skills/sakka/SKILL.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 見出し（prefix で始まる行）から、次の "### " か "## " 見出しの前までを取り出す
section() {
  awk -v p="$1" '
    started && (/^### / || /^## /) { exit }
    index($0, p) == 1 { started = 1; print; next }
    started { print }
  ' "${f}"
}

section "## 8." > "${d}/s8.txt"
section "### 4.1" > "${d}/s41.txt"

rc=0
if [ ! -s "${d}/s8.txt" ]; then
  echo "NG: ${f} に「## 8.」で始まる見出しの節が無い"
  rc=1
fi
if [ ! -s "${d}/s41.txt" ]; then
  echo "NG: ${f} に「### 4.1」で始まる見出しの節が無い"
  rc=1
fi
[ "${rc}" -ne 0 ] && exit "${rc}"

s8="${d}/s8.txt"
s41="${d}/s41.txt"

if ! grep -F '選択肢' "${s8}" | grep -F '例' | grep -E '出せない|無い|ない' >/dev/null; then
  echo "NG: 8 章の節に「選択肢」と「例」と（「出せない」「無い」「ない」のどれか）を含む行が無い"
  rc=1
fi
if ! grep -F '2〜4' "${s8}" | grep -F 'おすすめ' | grep -F '理由' >/dev/null; then
  echo "NG: 8 章の節に「2〜4」と「おすすめ」と「理由」を含む行が無い"
  rc=1
fi
if ! grep -F '1〜2 問' "${s8}" >/dev/null; then
  echo "NG: 8 章の節に「1〜2 問」を含む行が無い"
  rc=1
fi
if ! grep -F '最初' "${s41}" | grep -F '使う人' | grep -F '目的' >/dev/null; then
  echo "NG: 4.1 の節に「最初」と「使う人」と「目的」を含む行が無い"
  rc=1
fi
if ! grep -F 'ペルソナ' "${s41}" | grep -F '案' | grep -F '承認' >/dev/null; then
  echo "NG: 4.1 の節に「ペルソナ」と「案」と「承認」を含む行が無い"
  rc=1
fi

exit "${rc}"
