#!/usr/bin/env bash
# daihon-check: license-dual/s1-c3
# def-hash: sha256:b7225b5d9280a8cd72322bc2e3df1dfd4ffe80db203e80ddd4369693ccc98615
# リポジトリのルートで LICENSE-MIT を読み、著作権の行・2 つの文・@ が無いことを確かめる
set -u

f="LICENSE-MIT"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} がリポジトリのルートに無い"
  exit 1
fi

fail=0

# Copyright で始まる行がちょうど 1 行
n="$(grep -c '^Copyright' "${f}")"
if [ "${n}" != "1" ]; then
  echo "NG: Copyright で始まる行が ${n} 行（1 行であるべき）"
  grep -n '^Copyright' "${f}"
  fail=1
else
  line="$(grep '^Copyright' "${f}")"
  if [ "${line}" != "Copyright (c) 2026 maromocooo" ]; then
    echo "NG: 著作権の行が違う: [${line}]"
    fail=1
  fi
fi

for s in \
  'Permission is hereby granted, free of charge, to any person obtaining a copy' \
  'THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND'; do
  if ! grep -qF -- "${s}" "${f}"; then
    echo "NG: 次の文が無い: ${s}"
    fail=1
  fi
done

if grep -qF '@' "${f}"; then
  echo "NG: @ がある"
  grep -nF '@' "${f}"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: ${f} の著作権の行は Copyright (c) 2026 maromocooo の 1 行だけ、2 つの文を含み、@ は無い"
exit 0
