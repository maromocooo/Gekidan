#!/usr/bin/env bash
# daihon-check: script-keep-mark/s3-c1
# def-hash: sha256:ef761d45f34f40696033b41103056d2bc02b774f62125c99e588da5389605655
# README（英語と日本語）の DAIHON_AGENT の行に、unset と env -i を含む行と 77 を含む行があり、
# 英語の README の出た行にひらがな・カタカナが無いことを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので、ひらがな・カタカナを調べられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

grep -n 'DAIHON_AGENT' Kantoku/README.ja.md Kantoku/README.md > "${d}/out.txt"
rc=$?
if [ "${rc}" -gt 1 ]; then
  echo "NG: grep が終了コード ${rc} で失敗した（README が無い？）"
  exit 1
fi

# 目印を外す書き方の文字列は、このスクリプト自身が検査に引っかからないよう分けてつなぐ
e_word="env"
envi="${e_word} -i"

fail=0
for f in Kantoku/README.ja.md Kantoku/README.md; do
  grep -F "${f}:" "${d}/out.txt" > "${d}/lines.txt" || true
  if ! grep -F 'unset' "${d}/lines.txt" | grep -F -q -e "${envi}"; then
    echo "NG: ${f} の DAIHON_AGENT の行に、unset と ${envi} をどちらも含む行が無い"
    fail=1
  fi
  if ! grep -F -q '77' "${d}/lines.txt"; then
    echo "NG: ${f} の DAIHON_AGENT の行に、77 を含む行が無い"
    fail=1
  fi
done

grep -F 'Kantoku/README.md:' "${d}/out.txt" > "${d}/en.txt" || true
kana="$(perl -CSD -ne 'print if /[\x{3040}-\x{309F}\x{30A0}-\x{30FF}]/' "${d}/en.txt")"
if [ -n "${kana}" ]; then
  echo "NG: README.md の出た行にひらがなかカタカナがある: $(printf '%s' "${kana}" | head -n 1 | cut -c1-120)"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: 2 つの README に unset と ${envi} を含む行と 77 を含む行があり、README.md の行にかなは無い"
exit 0
