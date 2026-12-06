#!/usr/bin/env bash
# daihon-check: fix-verdict-unverified/s3-c1
# def-hash: sha256:ec080cf451b898115543e79b9c3b89b6d659d56140b4ba7f1a96f85e2ac58e8a
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if [ ! -f Kantoku/README.ja.md ] || [ ! -f Kantoku/README.md ]; then
  echo "NG: Kantoku/README.ja.md か Kantoku/README.md が無い"
  exit 1
fi

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので、ひらがなとカタカナを調べられない"
  exit 77
fi

grep -n -- '--no-model' Kantoku/README.ja.md | grep '検証待ち' | grep 'merge しない' > "${d}/ja.txt"
grep -n -- '--no-model' Kantoku/README.md | grep -i 'pending' | grep -i 'do not merge' > "${d}/en.txt"

fail=0
if [ ! -s "${d}/ja.txt" ]; then
  echo "NG: README.ja.md に --no-model・検証待ち・merge しない を含む行が無い"
  fail=1
fi
if [ ! -s "${d}/en.txt" ]; then
  echo "NG: README.md に --no-model・pending・do not merge を含む行が無い"
  fail=1
fi

if [ -s "${d}/en.txt" ]; then
  kana="$(perl -CSD -ne 'print if /[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/' "${d}/en.txt")"
  if [ -n "${kana}" ]; then
    echo "NG: README.md の該当の行にひらがなかカタカナがある: $(printf '%s' "${kana}" | head -n 1 | cut -c1-80)"
    fail=1
  fi
fi

exit "${fail}"
