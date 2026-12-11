#!/usr/bin/env bash
# daihon-check: own-scripts-no-mac-tools/s1-c2
# def-hash: sha256:d19b9f171e4c18d6b75f537b2dbb3c90af6952e2517973c9c177e0c86506bc36
# browser-view の再実行用スクリプトに textutil が無く、daihon validate に browser-view の V2-STATE-SCRIPT 行が無いことを確かめる
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからないので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

grep -rl textutil docs/daihon/state/scripts/browser-view >"${d}/grep.out" 2>"${d}/grep.err"
gcode=$?
if [ "${gcode}" -ne 1 ]; then
  n="$(wc -l <"${d}/grep.out" | tr -d ' ')"
  first="$(head -n 1 "${d}/grep.out")"
  echo "NG: grep -rl textutil の終了コードが ${gcode}（1 でない）。当たったファイル ${n} 個（例: ${first}）"
  fail=1
elif [ -s "${d}/grep.out" ]; then
  echo "NG: grep -rl textutil が何かを出した: $(head -n 1 "${d}/grep.out")"
  fail=1
fi

daihon validate >"${d}/validate.out" 2>&1
if grep -F 'V2-STATE-SCRIPT' "${d}/validate.out" | grep -F 'docs/daihon/state/scripts/browser-view/' >"${d}/bv.out"; then
  echo "NG: daihon validate に browser-view の V2-STATE-SCRIPT 行がある: $(head -n 1 "${d}/bv.out")"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
