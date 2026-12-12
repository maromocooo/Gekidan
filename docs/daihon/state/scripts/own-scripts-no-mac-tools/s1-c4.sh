#!/usr/bin/env bash
# daihon-check: own-scripts-no-mac-tools/s1-c4
# def-hash: sha256:614b4dc51287a8142c491f21497e0a6952045f6071f14be4e1cca654575c032e
# browser-view の自動の確認の行にホームの下の Gekidan の語が無く、
# 再実行用スクリプトでホームの下の Gekidan を指す所は .tools/ だけ
set -u

md="docs/daihon/scenarios/browser-view.md"
dir="docs/daihon/state/scripts/browser-view"

if [ ! -f "${md}" ]; then
  echo "NG: ${md} が無い"
  exit 1
fi
if [ ! -d "${dir}" ]; then
  echo "NG: ${dir} が無い"
  exit 1
fi

fail=0

# 1) 自動の確認の行（- [auto] で始まる行）だけを対象に、ホームの下の Gekidan の語を探す
auto_lines="$(grep -E '^- \[auto\]' "${md}" || true)"
hit_lines="$(printf '%s\n' "${auto_lines}" | grep -E '~/Gekidan|\$HOME/Gekidan|\$\{HOME\}/Gekidan' || true)"
if [ -n "${hit_lines}" ]; then
  first="$(printf '%s\n' "${hit_lines}" | head -n 1 | cut -c1-120)"
  echo "NG: browser-view.md の自動の確認の行にホームの下の Gekidan の語がある: ${first}"
  fail=1
fi

# 2) スクリプトの中でホームの下の Gekidan を指す道を出し、どれも /Gekidan/.tools/ を含むか
paths="$(grep -rhoE '(~|\$\{?HOME\}?)/Gekidan[^":[:space:]]*' "${dir}")"
rc=$?
if [ "${rc}" -ge 2 ]; then
  echo "NG: grep が終了コード ${rc} で失敗した"
  exit 1
fi
if [ -n "${paths}" ]; then
  bad="$(printf '%s\n' "${paths}" | grep -v '/Gekidan/\.tools/' || true)"
  if [ -n "${bad}" ]; then
    first="$(printf '%s\n' "${bad}" | head -n 1)"
    echo "NG: browser-view のスクリプトに /Gekidan/.tools/ を含まないホームの下の Gekidan の道がある: ${first}"
    fail=1
  fi
fi

exit "${fail}"
