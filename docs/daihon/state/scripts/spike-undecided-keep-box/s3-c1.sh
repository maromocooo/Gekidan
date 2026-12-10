#!/usr/bin/env bash
# daihon-check: spike-undecided-keep-box/s3-c1
# def-hash: sha256:9bd603c5797e9d30863c8815aa9c455ddcc09bdca26de82773f79c8644163c8b
#
# Kantoku/README.md と Kantoku/README.ja.md を読み、
# - どちらにも `kantoku spike run` を含む段落のどれかに `undecided`・`daihon check spike`・`prototypes/` がある
# - README.md のコードブロック（行頭の ``` で囲まれた所）の外に、ひらがな・カタカナが無い
# 段落: 空行で区切られたまとまり。リストの項目（行頭の - * + や 1.）は新しい段落として数える。
# コードブロックの中は段落に数えない。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
fail=0

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} がない"
    exit 1
  fi
done

if ! command -v perl >/dev/null 2>&1; then
  echo "perl がないので確かめられない" >&2
  exit 77
fi

# 段落ごとに調べ、条件を満たす段落があれば 0 で終わる
para_ok() {
  perl -CSD -Mutf8 -ne '
    BEGIN { $p = ""; $ok = 0; $in = 0; }
    sub flush {
      if (index($p, "kantoku spike run") >= 0
          && index($p, "undecided") >= 0
          && index($p, "daihon check spike") >= 0
          && index($p, "prototypes/") >= 0) { $ok = 1; }
      $p = "";
    }
    chomp;
    if (/^\s*```/) { flush(); $in = !$in; next; }
    next if $in;
    if (/^\s*$/) { flush(); next; }
    if (/^\s*(?:[-*+]|\d+[.)])\s/) { flush(); }
    $p .= $_ . "\n";
    END { flush(); exit($ok ? 0 : 1); }
  ' "$1"
}

for f in "${en}" "${ja}"; do
  if ! para_ok "${f}"; then
    echo "NG: ${f} に、kantoku spike run と undecided と daihon check spike と prototypes/ が揃う段落がない"
    fail=1
  fi
done

# README.md のコードブロックの外のひらがな・カタカナ
kana="$(perl -CSD -Mutf8 -ne '
  BEGIN { $in = 0; }
  if (/^\s*```/) { $in = !$in; next; }
  next if $in;
  if (/[\p{Hiragana}\p{Katakana}]/) { chomp; print "$.: " . substr($_, 0, 80) . "\n"; }
' "${en}")"
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

exit "${fail}"
