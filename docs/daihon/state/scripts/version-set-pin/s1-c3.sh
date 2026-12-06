#!/usr/bin/env bash
# daihon-check: version-set-pin/s1-c3
# def-hash: sha256:5031adb1a2a3816fc62ccf410c743dac8a6767a60f88b349a25eda4db1a81153
# Sakka/Cargo.lock と Kantoku/Cargo.lock の daihon-core が、s1-c1 の rev（R）を
# s1-c2 で読んだ Daihon の版で指していて、branch=dev がどこにも無いことを確かめる。
set -u

for f in Sakka/Cargo.toml Kantoku/crates/kantoku-core/Cargo.toml Sakka/Cargo.lock Kantoku/Cargo.lock; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done
if ! command -v git >/dev/null 2>&1; then
  echo "git が無いので実行できない"
  exit 77
fi

# s1-c1 の値: daihon-core の行の rev
rev_of() {
  grep -E '^[[:space:]]*daihon-core[[:space:]]*=' "$1" | head -n 1 \
    | sed -n 's/.*rev[[:space:]]*=[[:space:]]*"\([0-9a-f]\{40\}\)".*/\1/p'
}
r_sakka="$(rev_of Sakka/Cargo.toml)"
r_kantoku="$(rev_of Kantoku/crates/kantoku-core/Cargo.toml)"
if [ -z "${r_sakka}" ] || [ -z "${r_kantoku}" ]; then
  echo "NG: Cargo.toml の daihon-core の行に 40 桁の rev が無く R が決まらない（Sakka: '${r_sakka}'、Kantoku: '${r_kantoku}'）"
  exit 1
fi
if [ "${r_sakka}" != "${r_kantoku}" ]; then
  echo "NG: Sakka と Kantoku の daihon-core の rev が違い R が決まらない（Sakka: ${r_sakka}、Kantoku: ${r_kantoku}）"
  exit 1
fi
R="${r_sakka}"

# s1-c2 の値: その commit の Cargo.toml と crates/daihon-core/Cargo.toml の [package] の version
pkg_version() {
  awk '
    /^[[:space:]]*\[/ { insec = ($0 ~ /^[[:space:]]*\[package\][[:space:]]*$/) ; next }
    insec && /^[[:space:]]*version[[:space:]]*=/ {
      v = $0; sub(/^[^"]*"/, "", v); sub(/".*$/, "", v); print v; exit
    }'
}
v_root="$(git -C Daihon show "${R}:Cargo.toml" 2>/dev/null | pkg_version)"
v_core="$(git -C Daihon show "${R}:crates/daihon-core/Cargo.toml" 2>/dev/null | pkg_version)"
if [ -z "${v_root}" ] || [ -z "${v_core}" ]; then
  echo "NG: Daihon の commit ${R} の Cargo.toml から版を読めない（daihon: '${v_root}'、daihon-core: '${v_core}'）"
  exit 1
fi

want_source="git+https://github.com/maromocooo/Daihon?rev=${R}#${R}"
ng=0

for lock in Sakka/Cargo.lock Kantoku/Cargo.lock; do
  # name = "daihon-core" の [[package]] から version と source を抜き出す（複数あれば全部）
  entries="$(awk '
    function flush() { if (isdc) print ver "\t" src; isdc = 0; ver = ""; src = "" }
    /^\[\[package\]\]/ { flush(); next }
    /^\[/ { flush(); next }
    /^name = "daihon-core"$/ { isdc = 1; next }
    /^version = / { v = $0; sub(/^version = "/, "", v); sub(/"$/, "", v); ver = v; next }
    /^source = / { s = $0; sub(/^source = "/, "", s); sub(/"$/, "", s); src = s; next }
    END { flush() }
  ' "${lock}")"
  if [ -z "${entries}" ]; then
    echo "NG: ${lock} に name = \"daihon-core\" の [[package]] が無い"
    ng=1
    continue
  fi
  while IFS="$(printf '\t')" read -r ver src; do
    if [ "${src}" != "${want_source}" ]; then
      echo "NG: ${lock} の daihon-core の source が ${want_source} でない（実際: '${src}'）"
      ng=1
    fi
    if [ "${ver}" != "${v_root}" ] || [ "${ver}" != "${v_core}" ]; then
      echo "NG: ${lock} の daihon-core の version '${ver}' が Daihon の版（daihon: ${v_root}、daihon-core: ${v_core}）と違う"
      ng=1
    fi
  done <<ENTRIES
${entries}
ENTRIES
  if grep -q 'branch=dev' "${lock}"; then
    echo "NG: ${lock} に branch=dev がある（$(grep -n 'branch=dev' "${lock}" | head -n 1 | cut -c1-120)）"
    ng=1
  fi
done

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: 2 つの Cargo.lock の daihon-core は rev=${R} を版 ${v_root} で指し、branch=dev は無い"
exit 0
