#!/usr/bin/env bash
# daihon-check: fix-verify-pending/s3-c1
# def-hash: sha256:2b065952ac8fc4d68e6186c10c7ff684da8b3dfa8f54c3ef1dcbbf9ed14c6d25
# README（日本語・英語）の --dry-run の行に、検証待ち / pending の説明があるかを確かめる。
set -u

ja_file="Kantoku/README.ja.md"
en_file="Kantoku/README.md"
if [ ! -f "${ja_file}" ] || [ ! -f "${en_file}" ]; then
  echo "NG: README が見つからない"
  exit 1
fi
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので、ひらがな・カタカナを調べられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

grep -n -- '--dry-run' "${ja_file}" | grep '検証待ち' > "${d}/ja.txt"
grep -n -- '--dry-run' "${en_file}" | grep -i 'pending' > "${d}/en.txt"

ja_count="$(grep -c '' "${d}/ja.txt")"
en_count="$(grep -c '' "${d}/en.txt")"
echo "日本語の行: ${ja_count}"
echo "英語の行: ${en_count}"

if [ "${ja_count}" -lt 1 ]; then
  echo "NG: 日本語の README に --dry-run と 検証待ち を含む行が無い"
  exit 1
fi
if [ "${en_count}" -lt 1 ]; then
  echo "NG: 英語の README に --dry-run と pending を含む行が無い"
  exit 1
fi

# 日本語の行に --scenario と --no-model がある
if ! grep -F -- '--scenario' "${d}/ja.txt" | grep -F -q -- '--no-model'; then
  echo "NG: 日本語の行に --scenario と --no-model がそろっていない"
  exit 1
fi

# 英語の行にひらがな・カタカナが無い
kana="$(perl -CSD -ne 'print if /[\p{Hiragana}\p{Katakana}]/' "${d}/en.txt")"
if [ -n "${kana}" ]; then
  echo "NG: 英語の行にひらがなかカタカナがある:"
  echo "${kana}"
  exit 1
fi

# 英語の行に --scenario と --no-model がある
if ! grep -F -- '--scenario' "${d}/en.txt" | grep -F -q -- '--no-model'; then
  echo "NG: 英語の行に --scenario と --no-model がそろっていない"
  exit 1
fi

echo "OK: 日本語・英語の README の --dry-run の行に、検証待ち / pending と --scenario・--no-model がある"
exit 0
