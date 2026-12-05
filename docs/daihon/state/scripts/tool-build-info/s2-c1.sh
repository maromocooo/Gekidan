#!/usr/bin/env bash
# daihon-check: tool-build-info/s2-c1
# def-hash: sha256:ed34b6ecc34112f542f086955089ff4d40a3d2ef5d25cf52ec5d9d8d45a329db
# README（Daihon と Sakka、英語と日本語）に build-info と環境変数の行があり、英語の README の出た行にひらがな・カタカナが無いことを確かめる
set -u

command -v perl >/dev/null 2>&1 || { echo "perl がないので確かめられない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

for f in Daihon/README.ja.md Daihon/README.md Sakka/README.ja.md Sakka/README.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
  fi
done
[ "${fail}" -eq 0 ] || exit 1

grep -n 'build-info' Daihon/README.ja.md Daihon/README.md Sakka/README.ja.md Sakka/README.md > "${d}/bi.txt"
grep -n 'DAIHON_BUILD_SOURCE' Daihon/README.ja.md Daihon/README.md > "${d}/dv.txt"
grep -n 'SAKKA_BUILD_SOURCE' Sakka/README.ja.md Sakka/README.md > "${d}/sv.txt"

check_has() {
  # $1: 結果のファイル, $2: README のファイル, $3: 何の行か
  if grep -q "^${2}:" "${1}"; then
    echo "OK: ${2} に ${3} の行がある"
  else
    echo "NG: ${2} に ${3} の行が無い"
    fail=1
  fi
}

for f in Daihon/README.ja.md Daihon/README.md Sakka/README.ja.md Sakka/README.md; do
  check_has "${d}/bi.txt" "${f}" "build-info"
done
for f in Daihon/README.ja.md Daihon/README.md; do
  check_has "${d}/dv.txt" "${f}" "DAIHON_BUILD_SOURCE"
done
for f in Sakka/README.ja.md Sakka/README.md; do
  check_has "${d}/sv.txt" "${f}" "SAKKA_BUILD_SOURCE"
done

# 英語の README の出た行（3 つの grep のどれかで出た行）に、ひらがなとカタカナが無い
cat "${d}/bi.txt" "${d}/dv.txt" "${d}/sv.txt" | grep -E '^(Daihon/README\.md|Sakka/README\.md):' > "${d}/en.txt" || true
perl -CSD -ne 'print if /[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/' "${d}/en.txt" > "${d}/kana.txt"
if [ -s "${d}/kana.txt" ]; then
  echo "NG: 英語の README の出た行にひらがな・カタカナがある:"
  cat "${d}/kana.txt"
  fail=1
else
  echo "OK: 英語の README の出た行（$(wc -l < "${d}/en.txt" | tr -d ' ') 行）にひらがな・カタカナが無い"
fi

[ "${fail}" -eq 0 ] || exit 1
exit 0
