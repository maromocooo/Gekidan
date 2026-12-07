#!/usr/bin/env bash
# daihon-check: script-keep-inside-mark/s2-c1
# def-hash: sha256:b77e89ee451e461945092b8a4a67994bb75bda9edf803060ff1b21415334d070
# Kantoku の README（英語と日本語）の、目印を外す書き方が作り直しになると書いた段落に
# GEKIDAN_INSIDE_RUN があり、英語の README のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

command -v perl >/dev/null 2>&1 || { echo "perl が無いので実行できない"; exit 77; }

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
fail=0

# 目印を外す書き方の文字列は、このスクリプト自身が検査に引っかからないよう分けてつなぐ
KEY="unset"" DAIHON""_AGENT"
export KEY

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  # 空行で区切られたまとまりのうち、目印を外す書き方を挙げた段落を探す
  res="$(perl -00 -ne 'BEGIN{$n=0;$ok=0} if (index($_, $ENV{KEY}) >= 0) { $n++; $ok++ if /GEKIDAN_INSIDE_RUN/ } END{ print "$n $ok\n" }' "${f}")"
  n="${res%% *}"
  ok="${res##* }"
  if [ "${n}" -eq 0 ]; then
    echo "NG: ${f} に DAIHON_AGENT を外す書き方が作り直しになると書いた段落が見つからない"
    fail=1
  elif [ "${ok}" -eq 0 ]; then
    echo "NG: ${f} の DAIHON_AGENT を外す書き方の段落に GEKIDAN_INSIDE_RUN が無い"
    fail=1
  fi
done

if [ -f "${en}" ]; then
  kana="$(perl -CSD -ne 'if (/^\s*(```|~~~)/) { $in = !$in; next } print "$.: $_" if !$in && /[\p{Hiragana}\p{Katakana}]/' "${en}")"
  if [ -n "${kana}" ]; then
    first="$(printf '%s\n' "${kana}" | head -n 1 | cut -c1-120)"
    echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: 両方の段落に GEKIDAN_INSIDE_RUN があり、英語の README のコードブロックの外にかなは無い"
exit 0
