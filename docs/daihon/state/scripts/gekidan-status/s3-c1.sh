#!/usr/bin/env bash
# daihon-check: gekidan-status/s3-c1
# def-hash: sha256:8d0b9d54e9067a7b4550414cd08a4dc52612ceb064bf71ad0ea51a844507a91b
# README.md と README.ja.md の両方に、`gekidan status` を含む `## ` 節があり、
# その節に scripts/build-gekidan.sh・gekidan project add・--json がある。
# README.md のコードブロックの外にひらがな・カタカナが無い。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

fail=0

for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  # `## ` 見出しで節に分け（コードブロックの中の行は見出しにしない）、
  # `gekidan status` を含む節を探し、その節に 3 つがそろうかを見る。
  res="$(perl -CSD -ne '
    BEGIN { $in = 0; $sec = ""; $found = 0; $ok = 0; }
    if (/^\s{0,3}(```|~~~)/) { $in = !$in; $sec .= $_; next; }
    if (!$in && /^## /) {
      if ($sec ne "" && index($sec, "gekidan status") >= 0) {
        $found = 1;
        $ok = 1 if index($sec, "scripts/build-gekidan.sh") >= 0
                && index($sec, "gekidan project add") >= 0
                && index($sec, "--json") >= 0;
      }
      $sec = $_; $head = 1; next;
    }
    $sec .= $_ if $head;
    END {
      if ($head && index($sec, "gekidan status") >= 0) {
        $found = 1;
        $ok = 1 if index($sec, "scripts/build-gekidan.sh") >= 0
                && index($sec, "gekidan project add") >= 0
                && index($sec, "--json") >= 0;
      }
      print $ok ? "ok" : ($found ? "missing" : "nosection");
    }
  ' "${f}")"
  case "${res}" in
    ok) ;;
    nosection)
      echo "NG: ${f} に、gekidan status を含む ## 節が無い"
      fail=1 ;;
    *)
      echo "NG: ${f} の gekidan status を含む節に、scripts/build-gekidan.sh・gekidan project add・--json のどれかが無い"
      fail=1 ;;
  esac
done

if [ -f README.md ]; then
  kana="$(perl -CSD -ne '
    if (/^\s{0,3}(```|~~~)/) { $in = !$in; next; }
    next if $in;
    if (/[\p{Hiragana}\p{Katakana}]/) { chomp; print "$.: $_\n"; }
  ' README.md)"
  if [ -n "${kana}" ]; then
    first="$(printf '%s\n' "${kana}" | head -n 1)"
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある（${first}）"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "README.md と README.ja.md の gekidan status の節を確かめた"
exit 0
