#!/usr/bin/env bash
# daihon-check: readme-english/s1-c1
# def-hash: sha256:292069d44c311f88424a57200d740f4b6fb319fdda7d2affa331f1130e3fa248
# 8 つの README がそろい、先頭 15 行で互いにリンクし、
# README.ja.md にひらがながあり、README.md のコードブロックの外にかなが無いことを確かめる。
set -u

command -v perl >/dev/null 2>&1 || { echo "perl が無いので実行できない"; exit 77; }

fail=0
dirs=". Daihon Sakka Kantoku"

for dir in ${dirs}; do
  en="${dir}/README.md"
  ja="${dir}/README.ja.md"
  [ "${dir}" = "." ] && en="README.md" && ja="README.ja.md"

  for f in "${en}" "${ja}"; do
    if [ ! -f "${f}" ]; then
      echo "NG: ${f} が無い"
      fail=1
    fi
  done

  # README.md: 先頭 15 行に同じフォルダの README.ja.md へのリンク
  if [ -f "${en}" ]; then
    if head -n 15 "${en}" | grep -Eq '(\]\(|href=["'"'"']|^[[:space:]]*\[[^]]+\]:[[:space:]]*<?)(\./)?README\.ja\.md([#?)"'"'"' >]|$)'; then
      echo "OK: ${en} の先頭 15 行に README.ja.md へのリンクがある"
    else
      echo "NG: ${en} の先頭 15 行に README.ja.md へのリンクが無い"
      fail=1
    fi

    # コードブロックの外のひらがな・カタカナ
    kana="$(perl -CSD -ne '
      BEGIN { $in = 0 }
      if (/^ {0,3}```/) { $in = !$in; next }
      next if $in;
      if (/[\x{3041}-\x{309F}\x{30A0}-\x{30FA}\x{30FC}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) {
        chomp; print "  " . $. . ": " . $_ . "\n";
      }
    ' "${en}")"
    if [ -n "${kana}" ]; then
      echo "NG: ${en} のコードブロックの外にひらがな・カタカナがある"
      printf '%s\n' "${kana}" | head -n 5
      fail=1
    else
      echo "OK: ${en} のコードブロックの外にひらがな・カタカナが無い"
    fi
  fi

  # README.ja.md: 先頭 15 行に同じフォルダの README.md へのリンク、ひらがながある
  if [ -f "${ja}" ]; then
    if head -n 15 "${ja}" | grep -Eq '(\]\(|href=["'"'"']|^[[:space:]]*\[[^]]+\]:[[:space:]]*<?)(\./)?README\.md([#?)"'"'"' >]|$)'; then
      echo "OK: ${ja} の先頭 15 行に README.md へのリンクがある"
    else
      echo "NG: ${ja} の先頭 15 行に README.md へのリンクが無い"
      fail=1
    fi
    if perl -CSD -ne 'if (/[\x{3041}-\x{309F}]/) { $f = 1 } END { exit($f ? 0 : 1) }' "${ja}"; then
      echo "OK: ${ja} にひらがながある"
    else
      echo "NG: ${ja} にひらがなが無い"
      fail=1
    fi
  fi
done

exit "${fail}"
