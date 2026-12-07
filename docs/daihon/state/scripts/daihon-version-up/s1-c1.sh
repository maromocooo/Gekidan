#!/usr/bin/env bash
# daihon-check: daihon-version-up/s1-c1
# def-hash: sha256:7aab6eacd316080eff6ba2ab535459da8d17d16592a6840e99ea421745ac7535
# Daihon の daihon / daihon-core の版（cargo metadata の 2 つと Cargo.lock の 2 つ）が
# どれも同じ値で、版の番号として 0.2.0 以上であることを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため実行できない"
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからないため実行できない"
  exit 77
fi
if [ ! -f Daihon/Cargo.toml ] || [ ! -f Daihon/Cargo.lock ]; then
  echo "NG: Daihon/Cargo.toml か Daihon/Cargo.lock が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! (cd Daihon && cargo metadata --no-deps --offline --format-version 1 2>"${d}/meta.err" \
      | jq -r '.packages[] | "\(.name) \(.version)"' >"${d}/meta.txt"); then
  echo "NG: cargo metadata か jq が失敗した: $(head -n 3 "${d}/meta.err" | tr '\n' ' ')"
  exit 1
fi

meta_daihon="$(awk '$1 == "daihon" { print $2; exit }' "${d}/meta.txt")"
meta_core="$(awk '$1 == "daihon-core" { print $2; exit }' "${d}/meta.txt")"

lock_version() {
  awk -v want="$1" '
    /^\[\[package\]\]/ { inpkg = 1; name = ""; next }
    /^\[/ { inpkg = 0; next }
    inpkg && /^name = / { n = $0; sub(/^name = "/, "", n); sub(/".*$/, "", n); name = n; next }
    inpkg && /^version = / && name == want { v = $0; sub(/^version = "/, "", v); sub(/".*$/, "", v); print v; exit }
  ' Daihon/Cargo.lock
}
lock_daihon="$(lock_version daihon)"
lock_core="$(lock_version daihon-core)"

echo "cargo metadata: daihon=${meta_daihon:-なし} daihon-core=${meta_core:-なし}"
echo "Cargo.lock: daihon=${lock_daihon:-なし} daihon-core=${lock_core:-なし}"

for pair in "cargo metadata の daihon:${meta_daihon}" "cargo metadata の daihon-core:${meta_core}" \
            "Cargo.lock の daihon:${lock_daihon}" "Cargo.lock の daihon-core:${lock_core}"; do
  label="${pair%%:*}"
  val="${pair#*:}"
  if [ -z "${val}" ]; then
    echo "NG: ${label} の版が読めない"
    exit 1
  fi
done

if [ "${meta_daihon}" != "${meta_core}" ] || [ "${meta_daihon}" != "${lock_daihon}" ] || [ "${meta_daihon}" != "${lock_core}" ]; then
  echo "NG: 4 つの版がそろっていない（metadata: daihon=${meta_daihon} daihon-core=${meta_core}、Cargo.lock: daihon=${lock_daihon} daihon-core=${lock_core}）"
  exit 1
fi

v="${meta_daihon}"
# 版の番号として 0.2.0 以上か（semver: 本体を数で比べ、本体が同じならプレリリース付きは小さい）
cmp="$(printf '%s\n' "${v}" | awk '
  {
    s = $0; sub(/\+.*$/, "", s)
    pre = ""
    if (index(s, "-") > 0) { pre = substr(s, index(s, "-") + 1); s = substr(s, 1, index(s, "-") - 1) }
    n = split(s, a, ".")
    if (n != 3 || a[1] !~ /^[0-9]+$/ || a[2] !~ /^[0-9]+$/ || a[3] !~ /^[0-9]+$/) { print "bad"; exit }
    b[1] = 0; b[2] = 2; b[3] = 0
    for (i = 1; i <= 3; i++) {
      if (a[i] + 0 > b[i]) { print "ge"; exit }
      if (a[i] + 0 < b[i]) { print "lt"; exit }
    }
    if (pre != "") { print "lt" } else { print "ge" }
  }')"

case "${cmp}" in
  ge)
    echo "OK: 4 つの版がどれも ${v} で、0.2.0 以上"
    exit 0
    ;;
  bad)
    echo "NG: 版 ${v} を版の番号として読めない"
    exit 1
    ;;
  *)
    echo "NG: 版 ${v} が 0.2.0 より小さい"
    exit 1
    ;;
esac
