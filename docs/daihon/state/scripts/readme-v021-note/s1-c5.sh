#!/usr/bin/env bash
# daihon-check: readme-v021-note/s1-c5
# def-hash: sha256:837fb0444d253a526762dd4a5e214e46f8710694d9f0b377e709b3e6c6feeda6
# README.md の ## Project status の節で、コードブロックの外の「- 」で始まらない空でない行のどれかに
# SAKKA_AGENT_CMD の文字列と last argument・file の語（大小区別なし）が全部あり、ひらがな・カタカナが無いことを確かめる。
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

# SAKKA_AGENT_CMD・last argument・file が全部あり、ひらがな・カタカナが無い行を探す
perl -CSD -ne '
  BEGIN { $ok = 0; $partial = 0; }
  chomp;
  $has = (index($_, "SAKKA_AGENT_CMD") >= 0
          && /\blast\s+argument/i
          && /\bfile/i);
  if ($has) {
    if (/[\x{3041}-\x{309F}\x{30A0}-\x{30FF}]/) { $partial = 1; }
    else { $ok = 1; }
  }
  END {
    if ($ok) { exit 0; }
    if ($partial) { exit 2; }
    exit 1;
  }
' "${d}/lines.txt"
rc=$?
if [ "${rc}" -eq 0 ]; then
  echo "OK: ## Project status の節に、SAKKA_AGENT_CMD・last argument・file がそろい、かなの無い行がある"
  exit 0
elif [ "${rc}" -eq 2 ]; then
  echo "NG: SAKKA_AGENT_CMD・last argument・file がそろう行はあるが、ひらがなかカタカナが入っている"
  exit 1
else
  echo "NG: ## Project status の節（コードブロックの外、「- 」で始まらない行）に、SAKKA_AGENT_CMD・last argument・file が全部ある行が無い"
  exit 1
fi
