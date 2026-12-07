#!/usr/bin/env bash
# daihon-check: script-mark-reset/s2-c1
# def-hash: sha256:3071d6980a22a5343e2c2c635e1ba51fe64bd988b12e1130cf5fbb7463f89dd7
# Kantoku の README（英語と日本語）の、目印を外す書き方が作り直しになると書いた段落とその次の段落に、
# 印を外す書き方のスクリプトが置いてあるチェックの「通った」が検証待ち（pending / unverified）に戻ることが書いてあり、
# 英語の README のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

command -v perl >/dev/null 2>&1 || { echo "perl が無いので実行できない"; exit 77; }

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
fail=0

# 目印を外す書き方の文字列は、このスクリプト自身が検査に引っかからないよう分けてつなぐ
KEY="unset"" DAIHON""_AGENT"
export KEY

# 段落（空行で区切られたまとまり）のうち、目印を外す書き方を挙げた段落と、その次の段落を出す
pick() {
  perl -CSD -00 -ne 'BEGIN{$take=0} if ($take) { print; print "\n\n"; $take=0; next } if (index($_, $ENV{KEY}) >= 0) { print; print "\n\n"; $take=1 }' "$1"
}

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
  fi
done
[ "${fail}" -ne 0 ] && exit 1

# 日本語: 「検証待ち」と「戻」と「通った」が同じ文（。か改行で区切る）にある
ja_text="$(pick "${ja}")"
if [ -z "${ja_text}" ]; then
  echo "NG: ${ja} に DAIHON_AGENT を外す書き方が作り直しになると書いた段落が見つからない"
  fail=1
else
  ja_hit="$(printf '%s' "${ja_text}" | perl -Mutf8 -CSD -0777 -ne 'for my $s (split /[。\n]/, $_) { if ($s =~ /検証待ち/ && $s =~ /戻/ && $s =~ /通った/) { print substr($s, 0, 80), "\n"; last } }')"
  if [ -z "${ja_hit}" ]; then
    echo "NG: ${ja} の DAIHON_AGENT を外す書き方の段落とその次の段落に、印を外す書き方のスクリプトの「通った」が検証待ちに戻ることが書いてない"
    fail=1
  fi
fi

# 英語: pending か unverified と、passed と、戻ることを言う語が同じ文（. と空白か改行で区切る）にある
en_text="$(pick "${en}")"
if [ -z "${en_text}" ]; then
  echo "NG: ${en} に DAIHON_AGENT を外す書き方が rebuilt になると書いた段落が見つからない"
  fail=1
else
  en_hit="$(printf '%s' "${en_text}" | perl -Mutf8 -CSD -0777 -ne 'for my $s (split /\.\s+|\n/, $_) { if ($s =~ /\b(pending|unverified)\b/i && $s =~ /\bpass(ed)?\b/i && $s =~ /\b(back|reset|resets|revert|reverts|reverted|return|returns|returned|restor\w*|demot\w*|turn\w*|reopen\w*|moved?|goes|go|falls?|set)\b/i) { print substr($s, 0, 120), "\n"; last } }')"
  if [ -z "${en_hit}" ]; then
    echo "NG: ${en} の DAIHON_AGENT を外す書き方の段落とその次の段落に、前の passed が pending（unverified）に戻ることを言う文が無い"
    fail=1
  fi
fi

# 英語の README のコードブロックの外にひらがな・カタカナが無い
kana="$(perl -CSD -ne 'if (/^\s*(```|~~~)/) { $in = !$in; next } print "$.: $_" if !$in && /[\p{Hiragana}\p{Katakana}]/' "${en}")"
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1 | cut -c1-120)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: 日本語: ${ja_hit}"
echo "ok: 英語: ${en_hit}"
exit 0
