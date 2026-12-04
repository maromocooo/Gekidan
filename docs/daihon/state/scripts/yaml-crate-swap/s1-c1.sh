#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s1-c1
# def-hash: sha256:f8827417c4c833f9a6bd7627e6732970c3bd9eb2cfdc4b2992a9a90c41c24194
# Daihon/Cargo.lock の [[package]] の name と、daihon-core の [dependencies] のキーに
# 古い YAML の部品が残っていないことを確かめる。
set -u

lock="Daihon/Cargo.lock"
toml="Daihon/crates/daihon-core/Cargo.toml"
if [ ! -f "${lock}" ] || [ ! -f "${toml}" ]; then
  echo "見つからない: ${lock} または ${toml}" >&2
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# [[package]] の name を全部並べる
awk '
  /^\[\[package\]\][[:space:]]*$/ { inpkg = 1; next }
  /^\[/ { inpkg = 0 }
  inpkg && /^name[[:space:]]*=/ {
    v = $0; sub(/^name[[:space:]]*=[[:space:]]*"/, "", v); sub(/".*$/, "", v); print v
  }
' "${lock}" > "${d}/names.txt"

# daihon-core の [dependencies] のキーを並べる（[dependencies.xxx] の表の形も含む）
awk '
  /^\[dependencies\][[:space:]]*$/ { indeps = 1; next }
  /^\[dependencies\.[^]]+\][[:space:]]*$/ {
    k = $0; sub(/^\[dependencies\./, "", k); sub(/\].*$/, "", k); gsub(/"/, "", k); print k
    indeps = 0; next
  }
  /^\[/ { indeps = 0; next }
  indeps && /^[[:space:]]*[A-Za-z0-9_"-]+[[:space:]]*[=.]/ {
    k = $0; sub(/^[[:space:]]*/, "", k); sub(/[[:space:]]*[=.].*$/, "", k); gsub(/"/, "", k); print k
  }
' "${toml}" > "${d}/deps.txt"

echo "Cargo.lock の package 数: $(wc -l < "${d}/names.txt" | tr -d ' ')"
echo "daihon-core の依存のキー: $(tr '\n' ' ' < "${d}/deps.txt")"

if [ ! -s "${d}/names.txt" ]; then
  echo "Cargo.lock から package の name を 1 つも読めなかった" >&2
  exit 1
fi

fail=0
for bad in serde_yml libyml serde_yaml yaml-rust; do
  if grep -qxF "${bad}" "${d}/names.txt"; then
    echo "NG: Cargo.lock に ${bad} がある" >&2
    fail=1
  fi
done
if grep -qxF "serde_yml" "${d}/deps.txt"; then
  echo "NG: daihon-core の [dependencies] に serde_yml がある" >&2
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 古い YAML の部品は Cargo.lock にも daihon-core の依存にも無い"
exit 0
