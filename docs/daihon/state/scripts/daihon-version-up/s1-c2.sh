#!/usr/bin/env bash
# daihon-check: daihon-version-up/s1-c2
# def-hash: sha256:40b93b0cdde7cb0a04387d913f7d947c1104e6b2135a8936d8d706efe44e9443
# .tools/bin/daihon --version と build-info の 1 行めが「daihon <版>」で、
# <版> が Daihon/Cargo.toml の [package] の version と同じかを確かめる。
set -u

bin=".tools/bin/daihon"
toml="Daihon/Cargo.toml"

if [ ! -f "${toml}" ]; then
  echo "NG: ${toml} が見つからない"
  exit 1
fi
if [ ! -x "${bin}" ]; then
  echo "NG: ${bin} が実行できない（ない、または実行権がない）"
  exit 1
fi

# [package] の表の中の version だけを読む
want="$(awk '
  /^[[:space:]]*\[/ { in_pkg = ($0 ~ /^[[:space:]]*\[package\][[:space:]]*$/); next }
  in_pkg && /^[[:space:]]*version[[:space:]]*=/ {
    v = $0
    sub(/^[^=]*=[[:space:]]*"/, "", v)
    sub(/".*$/, "", v)
    print v
    exit
  }
' "${toml}")"

if [ -z "${want}" ]; then
  echo "NG: ${toml} の [package] に version が見つからない"
  exit 1
fi

fail=0
for sub in "--version" "build-info"; do
  out="$("${bin}" ${sub} 2>/dev/null)"
  code=$?
  if [ "${code}" -ne 0 ]; then
    echo "NG: daihon ${sub} の終了コードが ${code}"
    fail=1
    continue
  fi
  first="$(printf '%s\n' "${out}" | head -n 1)"
  if [ "${first}" != "daihon ${want}" ]; then
    echo "NG: daihon ${sub} の 1 行めが「${first}」で、「daihon ${want}」ではない"
    fail=1
  fi
done

exit "${fail}"
