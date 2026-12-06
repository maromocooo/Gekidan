#!/usr/bin/env bash
# daihon-check: sakka-answer/s3-c2
# def-hash: sha256:70f68c5bf5332093b5f3adbccc0a945989ed06ea39fdb517536ffc5a45101902
# Sakka の README（英語と日本語）に sakka answer・"answers"・"by"・proxy があり、
# 英語の README のコードブロックの外にひらがなとカタカナが無いことを確かめる。

set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

fail=0

for f in "Sakka/README.md" "Sakka/README.ja.md"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
  for p in 'sakka answer' '"answers"' '"by"' 'proxy'; do
    if ! grep -qF -- "${p}" "${f}"; then
      echo "NG: ${f} に ${p} が無い"
      fail=1
    fi
  done
done

# コードブロック（``` か ~~~ で囲んだ部分）の外の行で、ひらがな・カタカナを探す
kana="$(perl -CSD -ne '
  if (/^\s*(```|~~~)/) { $in = !$in; next; }
  next if $in;
  if (/[\x{3041}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) { chomp; print "$.: $_\n"; }
' Sakka/README.md)"
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1)"
  echo "NG: Sakka/README.md のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 2 つの README に sakka answer・\"answers\"・\"by\"・proxy があり、英語の README のコードブロックの外にかなが無い"
exit 0
