#!/usr/bin/env bash
# daihon-check: daihon-version-up/s1-c1
# def-hash: sha256:24355bd9c79a4715062efa13b273b79c1517819c918f3e1ac914b92960772497
# Daihon の daihon / daihon-core の版（cargo metadata と Cargo.lock の 4 つ）が同じ値で、0.2.1 以上かを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからない" >&2
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからない" >&2
  exit 77
fi
if [ ! -f Daihon/Cargo.toml ] || [ ! -f Daihon/Cargo.lock ]; then
  echo "NG: Daihon/Cargo.toml か Daihon/Cargo.lock が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 1. cargo metadata の版
if ! (cd Daihon && cargo metadata --no-deps --offline --format-version 1) >"${d}/meta.json" 2>"${d}/meta.err"; then
  echo "NG: cargo metadata が失敗した: $(head -n 1 "${d}/meta.err")"
  exit 1
fi
jq -r '.packages[] | "\(.name) \(.version)"' "${d}/meta.json" >"${d}/meta.txt" || {
  echo "NG: cargo metadata の出力を jq で読めない"
  exit 1
}

meta_daihon="$(awk '$1 == "daihon" { print $2; exit }' "${d}/meta.txt")"
meta_core="$(awk '$1 == "daihon-core" { print $2; exit }' "${d}/meta.txt")"

# 2. Cargo.lock の版
lock_version() {
  awk -v want="$1" '
    /^\[\[package\]\]/ { inpkg = 1; name = ""; next }
    inpkg && /^name = / { n = $0; sub(/^name = "/, "", n); sub(/"$/, "", n); name = n; next }
    inpkg && /^version = / && name == want { v = $0; sub(/^version = "/, "", v); sub(/"$/, "", v); print v; exit }
  ' Daihon/Cargo.lock
}
lock_daihon="$(lock_version daihon)"
lock_core="$(lock_version daihon-core)"

echo "cargo metadata: daihon=${meta_daihon:-?} daihon-core=${meta_core:-?}"
echo "Cargo.lock: daihon=${lock_daihon:-?} daihon-core=${lock_core:-?}"

[ -n "${meta_daihon}" ] || { echo "NG: cargo metadata に daihon が出ない"; exit 1; }
[ -n "${meta_core}" ] || { echo "NG: cargo metadata に daihon-core が出ない"; exit 1; }
[ -n "${lock_daihon}" ] || { echo "NG: Cargo.lock に name = \"daihon\" の版が無い"; exit 1; }
[ -n "${lock_core}" ] || { echo "NG: Cargo.lock に name = \"daihon-core\" の版が無い"; exit 1; }

if [ "${meta_daihon}" != "${meta_core}" ] || [ "${meta_daihon}" != "${lock_daihon}" ] || [ "${meta_daihon}" != "${lock_core}" ]; then
  echo "NG: 4 つの版がそろっていない（metadata daihon=${meta_daihon} daihon-core=${meta_core}、Cargo.lock daihon=${lock_daihon} daihon-core=${lock_core}）"
  exit 1
fi

# 3. 版の番号として 0.2.1 以上か（major.minor.patch を数で比べる。pre-release 付きは 0.2.1 より小さい扱い）
ge="$(awk -v a="${meta_daihon}" -v b="0.2.1" '
  function core(s) { sub(/[-+].*$/, "", s); return s }
  BEGIN {
    pre = (a ~ /-/) ? 1 : 0
    na = split(core(a), x, "."); nb = split(core(b), y, ".")
    for (i = 1; i <= 3; i++) {
      xi = (i <= na) ? x[i] + 0 : 0; yi = (i <= nb) ? y[i] + 0 : 0
      if (xi > yi) { print "yes"; exit }
      if (xi < yi) { print "no"; exit }
    }
    if (pre) print "no"; else print "yes"
  }')"
if [ "${ge}" != "yes" ]; then
  echo "NG: 版 ${meta_daihon} が 0.2.1 より小さい"
  exit 1
fi

echo "OK: daihon と daihon-core の 4 つの版がどれも ${meta_daihon}（0.2.1 以上）"
exit 0
