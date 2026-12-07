#!/usr/bin/env bash
# daihon-check: gekidan-build-info/s3-c1
# def-hash: sha256:9dad9632049920ade39351f0fc2171bb414315bff30d5e7077d593b964385ad9
# Gekidan の README（英・日）に gekidan build-info と GEKIDAN_BUILD_SOURCE の行があり、
# Kantoku の README（英・日）の build-info を含む段落に gekidan があり、
# README.md と Kantoku/README.md のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

for t in perl awk grep; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が無いので確かめられない"
    exit 77
  fi
done

fail=0

for f in README.md README.ja.md Kantoku/README.md Kantoku/README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

for f in README.md README.ja.md; do
  if ! grep -n 'gekidan build-info' "${f}" >/dev/null; then
    echo "NG: ${f} に gekidan build-info を含む行が無い"
    fail=1
  fi
  if ! grep -n 'GEKIDAN_BUILD_SOURCE' "${f}" >/dev/null; then
    echo "NG: ${f} に GEKIDAN_BUILD_SOURCE を含む行が無い"
    fail=1
  fi
done

# 空行で区切られた段落のうち build-info を含むものに gekidan があるか
for f in Kantoku/README.md Kantoku/README.ja.md; do
  n="$(awk 'BEGIN{RS=""; c=0} /build-info/ && /gekidan/ {c++} END{print c}' "${f}")"
  if [ "${n:-0}" -lt 1 ]; then
    echo "NG: ${f} の build-info を含む段落に gekidan が無い"
    fail=1
  fi
done

# コードブロック（``` か ~~~ で囲んだ所）の外のひらがな・カタカナ
for f in README.md Kantoku/README.md; do
  hits="$(perl -CSD -ne 'if(/^\s*(```|~~~)/){$in=!$in;next} print "$.\n" if !$in && /[\x{3041}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/' "${f}" | tr '\n' ' ')"
  if [ -n "${hits}" ]; then
    echo "NG: ${f} のコードブロックの外にひらがなかカタカナがある（行: ${hits}）"
    fail=1
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: README の gekidan build-info・GEKIDAN_BUILD_SOURCE・Kantoku の段落・英語版のかな無しを確かめた"
exit 0
