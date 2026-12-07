#!/usr/bin/env bash
# daihon-check: enqueue-check/s2-c1
# def-hash: sha256:5032d09118ff4d64c504ec49d40445b015e57bda1077323b451dd3b607f5ee1c
# Kantoku の README（英語・日本語）の --enqueue を含む段落に --check があり、
# 英語の README のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
fail=0

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  # 空行で区切った段落のうち、--enqueue と --check の両方を含むものの数
  n="$(perl -CSD -e '
    local $/ = undef; my $t = <STDIN>;
    my @p = split /\n[ \t]*\n/, $t; my $c = 0;
    for (@p) { $c++ if index($_, "--enqueue") >= 0 && index($_, "--check") >= 0; }
    print $c;' < "${f}")"
  if [ "${n:-0}" -lt 1 ]; then
    echo "NG: ${f} の --enqueue を含む段落のどれにも --check が無い"
    fail=1
  fi
done

if [ -f "${en}" ]; then
  kana="$(perl -CSD -ne '
    if (/^\s*(```|~~~)/) { $in = !$in; next; }
    next if $in;
    if (/[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) { print "$.: $_"; }
  ' < "${en}")"
  if [ -n "${kana}" ]; then
    first="$(printf '%s\n' "${kana}" | head -n 1 | cut -c1-120)"
    echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（行 ${first}）"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 両方の README の --enqueue の段落に --check があり、英語の README のコードブロックの外に仮名が無い"
exit 0
