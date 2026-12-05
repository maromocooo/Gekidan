#!/usr/bin/env bash
# daihon-check: fix-tool-fresh/s1-c3
# def-hash: sha256:79fd2c776e922473b618395d3b9ee15e7cd99f0f4706f1ef0f8d6696ad0131a0
# KANTOKU_BUILD_SOURCE が無い場所のとき、build-info が「比べられない」と答えることを確かめる。
set -u

PATH="${PATH}:${HOME}/Gekidan/.tools/bin"
command -v kantoku >/dev/null 2>&1 || { echo "SKIP: kantoku が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "SKIP: jq が見つからない"; exit 77; }

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

KANTOKU_BUILD_SOURCE="${D}/none" kantoku build-info --json > "${D}/out.json" 2> "${D}/err.json"
jcode=$?
KANTOKU_BUILD_SOURCE="${D}/none" kantoku build-info > "${D}/out.txt" 2> "${D}/err.txt"
tcode=$?

if [ "${jcode}" != "0" ]; then
  ng "build-info --json の終了コードが 0 でない（${jcode}）: $(head -c 300 "${D}/err.json")"
fi
if [ "${tcode}" != "0" ]; then
  ng "build-info の終了コードが 0 でない（${tcode}）: $(head -c 300 "${D}/err.txt")"
fi

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "build-info --json の出力が JSON でない"
else
  sc="$(jq -r 'if has("source_check") then (.source_check | tostring) else "<無い>" end' "${D}/out.json")"
  if [ "${sc}" != "unknown" ]; then
    ng "source_check が unknown でない（${sc}）"
  fi
  if ! jq -e 'has("source_hash_now") and (.source_hash_now == null)' "${D}/out.json" >/dev/null; then
    ng "source_hash_now が null でない（$(jq -c '.source_hash_now' "${D}/out.json")）"
  fi
fi

if ! grep -q '比べられない' "${D}/out.txt"; then
  ng "--json なしの出力に「比べられない」が無い"
fi

if [ "${fail}" != "0" ]; then
  exit 1
fi
echo "OK: どちらも終了コード 0、source_check=unknown、source_hash_now=null、--json なしに「比べられない」がある"
exit 0
