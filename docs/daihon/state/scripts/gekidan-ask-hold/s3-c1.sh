#!/usr/bin/env bash
# daihon-check: gekidan-ask-hold/s3-c1
# def-hash: sha256:d395969dbc47e3e5df199c332bcaad62909f46b91ac130bcadc0c09ef9e59761
# README.md と README.ja.md の `gekidan status` を含む `## ` 節に held と auto-fix-running.json があり、
# 日本語の節に「預か」、英語の節に hold があること、
# README.md のコードブロックの外にひらがな・カタカナが無いことを確かめる。

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が見つからない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

check_sections() {
  # $1: ファイル、$2 以降: 節に要る語
  f="$1"; shift
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    return
  fi
  rm -f "${d}"/sec-*
  awk -v out="${d}/sec-" '
    BEGIN { n = 0 }
    /^[ \t]*```/ { inb = !inb }
    !inb && /^## / { n++ }
    { print > (out n) }
  ' "${f}"
  ok_any=0
  report=""
  for s in "${d}"/sec-*; do
    [ -f "${s}" ] || continue
    grep -qF 'gekidan status' "${s}" || continue
    head1="$(head -n 1 "${s}")"
    miss=""
    for w in "$@"; do
      if ! grep -qF -- "${w}" "${s}"; then
        miss="${miss} ${w}"
      fi
    done
    if [ -z "${miss}" ]; then
      ok_any=1
      echo "${f}: 節「${head1}」に語が全部ある"
    else
      report="${report} [${head1}: 無い語${miss}]"
    fi
  done
  if [ "${ok_any}" != "1" ]; then
    if [ -z "${report}" ]; then
      echo "NG: ${f} に gekidan status を含む ## 節が無い"
    else
      echo "NG: ${f} の gekidan status を含む節に足りない語がある:${report}"
    fi
    fail=1
  fi
}

check_sections README.md 'held' 'auto-fix-running.json' 'hold'
check_sections README.ja.md 'held' 'auto-fix-running.json' '預か'

# README.md のコードブロック（``` の囲み）の外にひらがな・カタカナが無いか
if [ -f README.md ]; then
  perl -CSD -ne '
    if (/^\s*```/) { $inb = !$inb; next }
    next if $inb;
    if (/[\p{Hiragana}\p{Katakana}]/) { chomp; print "$.: $_\n" }
  ' README.md > "${d}/kana.txt"
  if [ -s "${d}/kana.txt" ]; then
    first="$(head -n 1 "${d}/kana.txt" | cut -c1-200)"
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある（$(wc -l < "${d}/kana.txt" | tr -d ' ') 行。最初: ${first}）"
    fail=1
  else
    echo "README.md: コードブロックの外にひらがな・カタカナは無い"
  fi
fi

exit "${fail}"
