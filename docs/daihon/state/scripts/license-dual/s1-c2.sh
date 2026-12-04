#!/usr/bin/env bash
# daihon-check: license-dual/s1-c2
# def-hash: sha256:58b41b96761c04470f11fce4cf953222458953d1a507dd794608099f246b8f61
# リポジトリのルートで LICENSE-APACHE を読み、行の数・決まった行の順番・名前と @ が無いことを確かめる。
set -u

f="LICENSE-APACHE"

if [ ! -f "${f}" ]; then
  echo "NG: ${f} がリポジトリのルートに無い"
  exit 1
fi

fail=0

# 1. 行の数（wc -l）が 202
lines="$(wc -l < "${f}" | tr -d '[:space:]')"
if [ "${lines}" != "202" ]; then
  echo "NG: wc -l が ${lines} 行（期待は 202）"
  fail=1
else
  echo "OK: wc -l が 202"
fi

# 2. 前後の空白を除いてちょうど合う行が、この順にある
missing="$(awk '
  BEGIN {
    n = 5
    want[1] = "Apache License"
    want[2] = "Version 2.0, January 2004"
    want[3] = "TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION"
    want[4] = "END OF TERMS AND CONDITIONS"
    want[5] = "Copyright [yyyy] [name of copyright owner]"
    i = 1
  }
  {
    s = $0
    gsub(/^[ \t\r\f\v]+/, "", s)
    gsub(/[ \t\r\f\v]+$/, "", s)
    if (i <= n && s == want[i]) { i++ }
  }
  END {
    if (i <= n) { print want[i] }
  }
' "${f}")"
if [ -n "${missing}" ]; then
  echo "NG: 順番どおりに見つからない行: ${missing}"
  fail=1
else
  echo "OK: 5 つの行がこの順にある"
fi

# 3. maromocooo と @ がどこにも無い
if grep -q 'maromocooo' "${f}"; then
  echo "NG: maromocooo が含まれている"
  fail=1
else
  echo "OK: maromocooo は無い"
fi
if grep -q '@' "${f}"; then
  echo "NG: @ が含まれている"
  fail=1
else
  echo "OK: @ は無い"
fi

exit "${fail}"
