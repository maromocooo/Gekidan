#!/usr/bin/env bash
# daihon-check: fix-verdict-all-auto/s3-c1
# def-hash: sha256:41d0ad52b54162c47d050c27c893031127904914d692a1ff9237be463caf411b
# Kantoku の README（英語・日本語）の `kantoku fix` の節に、対象のシナリオの
# 自動のチェックが 1 つでも通らなければ merge しないことと、確かめられなかった
# チェックの一覧のことが書いてあるか。英語の README のコードブロックの外にかなが無いか。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# `## ` か `### ` の見出しで区切った節のうち、`kantoku fix` を含むものだけを出す
# （コードブロックの中の行は見出しとして扱わない）
sections() {
  awk '
    /^[[:space:]]*(```|~~~)/ { inc = !inc }
    !inc && /^###? / { if (buf ~ /kantoku fix/) printf "%s", buf; buf = "" }
    { buf = buf $0 "\n" }
    END { if (buf ~ /kantoku fix/) printf "%s", buf }
  ' "$1"
}

sections "${en}" > "${d}/en.txt"
sections "${ja}" > "${d}/ja.txt"

rc=0
if [ ! -s "${d}/ja.txt" ]; then
  echo "NG: ${ja} に kantoku fix を含む節が無い"
  rc=1
fi
if [ ! -s "${d}/en.txt" ]; then
  echo "NG: ${en} に kantoku fix を含む節が無い"
  rc=1
fi

# 日本語: 対象のシナリオの自動のチェックが 1 つでも通っていなければ merge しない
if ! grep 'merge しない' "${d}/ja.txt" | grep '対象のシナリオ' | grep '自動のチェック' \
     | grep -E '(1|１|一|ひと) ?つでも' | grep -q '通っていな'; then
  echo "NG: ${ja} の kantoku fix の節に、対象のシナリオの自動のチェックが 1 つでも通っていなければ merge しない、という文が無い"
  rc=1
fi
# 日本語: 確かめられなかったチェックの一覧
if ! grep '確かめられなかった' "${d}/ja.txt" | grep -q '一覧'; then
  echo "NG: ${ja} の kantoku fix の節に、確かめられなかったチェックの一覧のことが書いていない"
  rc=1
fi
# 英語: do not merge と unverified / could not be verified を含む文
if ! grep -i 'do not merge' "${d}/en.txt" | grep -qiE 'unverified|could not be verified'; then
  echo "NG: ${en} の kantoku fix の節に、do not merge と unverified か could not be verified を含む文が無い"
  rc=1
fi

# 英語の README のコードブロックの外にひらがな・カタカナが無い
awk '/^[[:space:]]*(```|~~~)/ { inc = !inc; next } !inc { print NR ": " $0 }' "${en}" > "${d}/en-prose.txt"
perl -CSD -ne 'print if /[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/' "${d}/en-prose.txt" > "${d}/kana.txt"
if [ -s "${d}/kana.txt" ]; then
  first="$(head -n 1 "${d}/kana.txt" | cut -c1-120)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  rc=1
fi

exit "${rc}"
