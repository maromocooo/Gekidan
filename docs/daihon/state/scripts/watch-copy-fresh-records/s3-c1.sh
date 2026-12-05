#!/usr/bin/env bash
# daihon-check: watch-copy-fresh-records/s3-c1
# def-hash: sha256:5c2393c12ab2acaacde6d977810da720773f4c90bcff081a288d9abc67d9c8b1
# README（日本語・英語）の写しの説明に、同じ見張りの記録が写しにも入ることが書いてあるかを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "SKIP: perl が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

ja="${d}/ja.txt"
en="${d}/en.txt"
grep -n '同じ見張り' Kantoku/README.ja.md > "${ja}"
grep -n 'same watch' Kantoku/README.md > "${en}"

ja_n="$(wc -l < "${ja}" | tr -d ' ')"
en_n="$(wc -l < "${en}" | tr -d ' ')"
if [ "${ja_n}" -lt 1 ]; then
  echo "NG: Kantoku/README.ja.md に '同じ見張り' の行が無い"
  exit 1
fi
if [ "${en_n}" -lt 1 ]; then
  echo "NG: Kantoku/README.md に 'same watch' の行が無い"
  exit 1
fi

# 同じ見張りの行のどれかに「写し」と「記録」がある
ja_hit="$(grep '写し' "${ja}" | grep '記録' | head -n 1 | cut -d: -f1)"
if [ -z "${ja_hit}" ]; then
  echo "NG: '同じ見張り' の行に '写し' と '記録' の両方を含む行が無い"
  exit 1
fi

# same watch の行のどれかに copy と record があり、その行にひらがなとカタカナが無い
en_hit="$(perl -CSD -ne '
  if (/copy/ && /record/ && !/[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) {
    my ($n) = split /:/, $_, 2; print "$n\n"; exit 0;
  }' "${en}")"
if [ -z "${en_hit}" ]; then
  echo "NG: 'same watch' の行に、copy と record を含みひらがなとカタカナの無い行が無い"
  exit 1
fi

echo "OK: README.ja.md ${ja_hit} 行目・README.md ${en_hit} 行目に写しの記録の説明がある"
exit 0
