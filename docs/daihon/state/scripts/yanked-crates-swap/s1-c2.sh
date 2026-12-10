#!/usr/bin/env bash
# daihon-check: yanked-crates-swap/s1-c2
# def-hash: sha256:026169c6f311ffdf1390c8b11b32036dc9822ae23cd5cf9435be7466aec05050
# Daihon・Kantoku・Sakka の Cargo.lock の pin-project-lite と、Kantoku の sha2 の版を確かめる。
set -u

# Cargo.lock の [[package]] のうち name が $2 のものの version を 1 行ずつ出す
versions() {
  awk -v want="$2" '
    /^\[\[package\]\]/ { name = ""; next }
    /^\[/ { name = ""; next }
    /^name = "/ { n = $0; sub(/^name = "/, "", n); sub(/".*$/, "", n); name = n; next }
    /^version = "/ { if (name == want) { v = $0; sub(/^version = "/, "", v); sub(/".*$/, "", v); print v } next }
  ' "$1"
}

fail=0

for repo in Daihon Kantoku Sakka; do
  lock="${repo}/Cargo.lock"
  if [ ! -f "${lock}" ]; then
    echo "NG: ${lock} が無い"
    fail=1
    continue
  fi
  vs="$(versions "${lock}" pin-project-lite)"
  if [ -z "${vs}" ]; then
    echo "NG: ${lock} に pin-project-lite が無い"
    fail=1
    continue
  fi
  if printf '%s\n' "${vs}" | grep -qx '0\.2\.18'; then
    echo "NG: ${lock} の pin-project-lite に 0.2.18 がある"
    fail=1
  fi
done

klock="Kantoku/Cargo.lock"
if [ -f "${klock}" ]; then
  svs="$(versions "${klock}" sha2)"
  if [ -z "${svs}" ]; then
    echo "NG: ${klock} に sha2 が無い"
    fail=1
  elif printf '%s\n' "${svs}" | grep -qx '0\.11\.2'; then
    echo "NG: ${klock} の sha2 に 0.11.2 がある"
    fail=1
  fi
fi

exit "${fail}"
