#!/usr/bin/env bash
# daihon-check: readme-v021-note/s1-c1
# def-hash: sha256:608e453580f27801ea56036d2f818141b32744be321612114ffcc4bacb7b17a0
# README.md の ## Project status の節で、コードブロックの外の「- 」で始まらない空でない行のどれかに
# v0.2.0・v0.2.1・2026-12-10・deadline（大小区別なし）が全部あり、ひらがな・カタカナが無いことを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

if [ ! -f README.md ]; then
  echo "NG: リポジトリのルートに README.md が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 節の行を集める（コードブロックの外、「- 」で始まらない、空でない）
perl -CSD -ne '
  BEGIN { $in = 0; $code = 0; $found = 0; }
  chomp; s/\r$//;
  if (!$in) {
    if (/^## Project status\s*$/) { $in = 1; $found = 1; }
    next;
  }
  if (/^\s*(```|~~~)/) { $code = !$code; next; }
  next if $code;
  if (/^## /) { $in = 0; next; }
  next if /^\s*$/;
  next if /^- /;
  print "$_\n";
  END { exit($found ? 0 : 3); }
' README.md > "${d}/lines.txt"
rc=$?
if [ "${rc}" -eq 3 ]; then
  echo "NG: README.md に ## Project status の見出しが無い"
  exit 1
elif [ "${rc}" -ne 0 ]; then
  echo "NG: README.md の ## Project status の節を読めなかった（perl の終了コード ${rc}）"
  exit 1
fi

if [ ! -s "${d}/lines.txt" ]; then
  echo "NG: ## Project status の節に、コードブロックの外で「- 」で始まらない空でない行が無い"
  exit 1
fi

# 4 つの語が全部あり、ひらがな・カタカナが無い行を探す
perl -CSD -ne '
  BEGIN { $ok = 0; $partial = ""; }
  chomp;
  $has = (index($_, "v0.2.0") >= 0 && index($_, "v0.2.1") >= 0
          && index($_, "2026-12-10") >= 0 && /deadline/i);
  if ($has) {
    if (/[\x{3041}-\x{309F}\x{30A0}-\x{30FF}]/) { $partial = $_; }
    else { $ok = 1; }
  }
  END {
    if ($ok) { exit 0; }
    if ($partial ne "") { print "kana\n"; exit 2; }
    exit 1;
  }
' "${d}/lines.txt" > "${d}/why.txt"
rc=$?
if [ "${rc}" -eq 0 ]; then
  echo "OK: ## Project status の節に、v0.2.0・v0.2.1・2026-12-10・deadline がそろい、かなの無い行がある"
  exit 0
elif [ "${rc}" -eq 2 ]; then
  echo "NG: v0.2.0・v0.2.1・2026-12-10・deadline がそろう行はあるが、ひらがなかカタカナが入っている"
  exit 1
else
  echo "NG: ## Project status の節（コードブロックの外、「- 」で始まらない行）に、v0.2.0・v0.2.1・2026-12-10・deadline が全部ある行が無い"
  exit 1
fi
