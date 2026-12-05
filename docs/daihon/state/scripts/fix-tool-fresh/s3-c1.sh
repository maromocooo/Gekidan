#!/bin/bash
# daihon-check: fix-tool-fresh/s3-c1
# def-hash: sha256:fe6154ecbc9a7ddc3b0d515bc9d9f2dc2b73d9f7ecd9ad6d93337a85c73a9c08
# Kantoku の README（英語と日本語）に build-info と KANTOKU_BUILD_SOURCE が書いてあるかを確かめる。
set -u

ja="Kantoku/README.ja.md"
en="Kantoku/README.md"

for f in "${ja}" "${en}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

if ! command -v perl >/dev/null 2>&1; then
  echo "SKIP: perl が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 期待どおりの操作（2 つの grep）
grep -n 'build-info' "${ja}" "${en}" > "${d}/bi.txt"
grep -n 'KANTOKU_BUILD_SOURCE' "${ja}" "${en}" > "${d}/src.txt"

fail=0

# 4 つのファイルと語の組のどれにも 1 行以上
for word in bi src; do
  for f in "${ja}" "${en}"; do
    n="$(grep -c -F "${f}:" "${d}/${word}.txt" || true)"
    if [ "${n}" -lt 1 ]; then
      echo "NG: ${f} に ${word} の語の行が無い"
      fail=1
    fi
  done
done

# README.ja.md の build-info の行のどれかに「判定」と「ソース」
grep -F "${ja}:" "${d}/bi.txt" | sed "s|^${ja}:||" > "${d}/ja_bi.txt"
if ! grep -F '判定' "${d}/ja_bi.txt" | grep -q -F 'ソース'; then
  echo "NG: ${ja} の build-info の行に 判定 と ソース をどちらも含む行が無い"
  fail=1
fi

# README.md の build-info の行のどれかに verdict と source
grep -F "${en}:" "${d}/bi.txt" | sed "s|^${en}:||" > "${d}/en_bi.txt"
if ! grep -F 'verdict' "${d}/en_bi.txt" | grep -q -F 'source'; then
  echo "NG: ${en} の build-info の行に verdict と source をどちらも含む行が無い"
  fail=1
fi

# README.md の出た行（2 つの grep の両方）にひらがなとカタカナが無い
cat "${d}/bi.txt" "${d}/src.txt" | grep -F "${en}:" > "${d}/en_all.txt" || true
kana="$(perl -CSD -ne 'print if /[\x{3040}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/' "${d}/en_all.txt")"
if [ -n "${kana}" ]; then
  echo "NG: ${en} の出た行にひらがなかカタカナがある:"
  echo "${kana}"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 4 つの組のどれにも行があり、判定・ソース／verdict・source の行があり、英語の README の出た行にかなが無い"
exit 0
