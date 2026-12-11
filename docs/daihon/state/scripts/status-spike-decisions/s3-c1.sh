#!/usr/bin/env bash
# daihon-check: status-spike-decisions/s3-c1
# def-hash: sha256:fad8a2d5229d3913ed9b2d03d5ac29b8006d907c9bcedc5a4248060fd867fcd2
# README.md と README.ja.md の `gekidan status` を見出しに含む `## ` 節を読み、
# sakka consult --spike・先行調査・spike の記述と、README.md のコードブロックの外にかなが無いことを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

# `## ` 見出しに `gekidan status` を含む節（次の `## ` 見出しの手前まで）を抜き出す
extract() {
  perl -CSD -ne '
    if (/^## /) { $in = (index($_, "gekidan status") >= 0) ? 1 : 0; $found = 1 if $in; }
    print if $in;
    END { exit($found ? 0 : 3); }
  ' "$1"
}

if ! extract README.md > "${d}/en.txt"; then
  echo "NG: README.md に gekidan status を見出しに含む ## の節が無い"
  exit 1
fi
if ! extract README.ja.md > "${d}/ja.txt"; then
  echo "NG: README.ja.md に gekidan status を見出しに含む ## の節が無い"
  exit 1
fi

fail=0
if ! grep -qF -- 'sakka consult --spike' "${d}/en.txt"; then
  echo "NG: README.md の gekidan status の節に sakka consult --spike が無い"
  fail=1
fi
if ! grep -qF -- 'sakka consult --spike' "${d}/ja.txt"; then
  echo "NG: README.ja.md の gekidan status の節に sakka consult --spike が無い"
  fail=1
fi
if ! grep -qF -- '先行調査' "${d}/ja.txt"; then
  echo "NG: README.ja.md の gekidan status の節に 先行調査 が無い"
  fail=1
fi
if ! grep -qF -- 'spike' "${d}/en.txt"; then
  echo "NG: README.md の gekidan status の節に spike が無い"
  fail=1
fi

# README.md 全体のうち、``` で囲んだコードブロックの外にひらがな・カタカナが無いこと
perl -CSD -ne '
  if (/^\s*```/) { $c = !$c; next; }
  print "$.: $_" if !$c && /[\p{Hiragana}\p{Katakana}\x{3040}-\x{30FF}\x{FF66}-\x{FF9F}]/;
' README.md > "${d}/kana.txt"
if [ -s "${d}/kana.txt" ]; then
  first="$(head -n 1 "${d}/kana.txt" | cut -c1-120)"
  echo "NG: README.md のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

exit "${fail}"
