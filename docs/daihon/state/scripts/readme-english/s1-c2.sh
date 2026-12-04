#!/usr/bin/env bash
# daihon-check: readme-english/s1-c2
# def-hash: sha256:4680125bdf11eb7b42dd6424f367dfcdadc78e0e939b535d5fd51b025f7c78f6
# Gekidan の README.md が英語で Gekidan と 4 つの役割を説明し、3 つのリポジトリへのリンクと
# Quick start の節を持つこと、Daihon・Sakka・Kantoku の README.md に Gekidan へのリンクがあることを確かめる。
set -u

command -v perl >/dev/null 2>&1 || exit 77

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }
ok() { echo "OK: $*"; }

root="README.md"
if [ ! -f "${root}" ]; then
  echo "NG: ${root} がない"
  exit 1
fi

# コードブロックの外の本文だけを取り出す
perl -ne 'if (/^\s*```/) { $in = !$in; next } print unless $in' "${root}" > "${d}/prose.txt"

# 英語で書いてあること: 本文にひらがな・カタカナが無い
kana="$(perl -CSD -ne 'print "$.: $_" if /[\x{3040}-\x{30FF}]/' "${d}/prose.txt" | head -n 3)"
if [ -n "${kana}" ]; then
  ng "README.md の本文にひらがなかカタカナがある（英語で書かれていない）:"
  echo "${kana}"
else
  ok "README.md の本文にひらがな・カタカナが無い"
fi

# Gekidan と 4 つの役割が本文（英単語を含む行）に出てくる
for name in Gekidan Daihon Sakka Kantoku Yakusha; do
  if perl -CSD -ne 'BEGIN { $n = shift @ARGV } s{\]\([^)]*\)}{]}g; s{https?://\S+}{}g; s{`[^`]*`}{}g; if (/\b\Q$n\E\b/) { my @w = /\b[A-Za-z]{2,}\b/g; if (@w >= 4) { $f = 1 } } END { exit($f ? 0 : 1) }' "${name}" "${d}/prose.txt"; then
    ok "README.md の本文に ${name} の英語の説明がある"
  else
    ng "README.md の本文に ${name} の英語の説明が見当たらない"
  fi
done

# 3 つのリポジトリへのリンク
for repo in Daihon Sakka Kantoku; do
  if grep -Eq "https://github\.com/maromocooo/${repo}([^A-Za-z0-9_-]|$)" "${root}"; then
    ok "README.md に https://github.com/maromocooo/${repo} へのリンクがある"
  else
    ng "README.md に https://github.com/maromocooo/${repo} へのリンクがない"
  fi
done

# Quick start の節
if grep -Eiq '^#{1,6}[[:space:]]+.*quick[ -]?start' "${root}"; then
  ok "README.md に Quick start の節がある"
else
  ng "README.md に Quick start の節がない"
fi

# 3 つの README.md に Gekidan へのリンク
for sub in Daihon Sakka Kantoku; do
  f="${sub}/README.md"
  if [ ! -f "${f}" ]; then
    ng "${f} がない"
    continue
  fi
  if grep -Eq 'https://github\.com/maromocooo/Gekidan([^A-Za-z0-9_-]|$)' "${f}"; then
    ok "${f} に Gekidan へのリンクがある"
  else
    ng "${f} に https://github.com/maromocooo/Gekidan へのリンクがない"
  fi
done

exit "${fail}"
