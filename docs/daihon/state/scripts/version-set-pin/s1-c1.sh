#!/usr/bin/env bash
# daihon-check: version-set-pin/s1-c1
# def-hash: sha256:40b30b5b8ae7976f9c30edbb541eff610cd8dd4198b91265fdfa2d97c7f333f8
# Sakka と Kantoku の daihon-core が、同じ 40 桁の rev で GitHub の Daihon を指していることを確かめる。
set -u

fail=0
revs=""

for f in "Sakka/Cargo.toml" "Kantoku/crates/kantoku-core/Cargo.toml"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  line="$(grep -m1 -E '^daihon-core' "${f}" || true)"
  if [ -z "${line}" ]; then
    echo "NG: ${f} に daihon-core で始まる行が無い"
    fail=1
    continue
  fi
  echo "${f}: ${line}"
  if ! printf '%s\n' "${line}" | grep -qF 'git = "https://github.com/maromocooo/Daihon"'; then
    echo "NG: ${f} の daihon-core の行に git = \"https://github.com/maromocooo/Daihon\" が無い"
    fail=1
  fi
  rev="$(printf '%s\n' "${line}" | grep -oE 'rev[[:space:]]*=[[:space:]]*"[0-9a-f]{40}"' | head -n1 | grep -oE '[0-9a-f]{40}' || true)"
  if [ -z "${rev}" ]; then
    echo "NG: ${f} の daihon-core の行に小文字の 16 進 40 桁の rev = \"…\" が無い"
    fail=1
  else
    revs="${revs}${rev}"$'\n'
  fi
  if printf '%s\n' "${line}" | grep -qE '(^|[{,[:space:]])branch[[:space:]]*='; then
    echo "NG: ${f} の daihon-core の行に branch がある"
    fail=1
  fi
  if printf '%s\n' "${line}" | grep -qE '(^|[{,[:space:]])tag[[:space:]]*='; then
    echo "NG: ${f} の daihon-core の行に tag がある"
    fail=1
  fi
done

if [ "${fail}" -eq 0 ]; then
  n="$(printf '%s' "${revs}" | sort -u | grep -c . || true)"
  if [ "${n}" != "1" ]; then
    echo "NG: 2 つの rev の値が違う: $(printf '%s' "${revs}" | tr '\n' ' ')"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: どちらも同じ rev $(printf '%s' "${revs}" | head -n1) で GitHub の Daihon を指している"
exit 0
