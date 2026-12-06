#!/usr/bin/env bash
# daihon-check: version-set-pin/s1-c2
# def-hash: sha256:8248eb175d015239bad14adfd3cf7cc1957fb2d20cdfdbaaeef03c8b80f75a46
# s1-c1 の rev を R として、Daihon の履歴に R があり HEAD の祖先であること、
# R の daihon と daihon-core の版が同じで、Sakka と kantoku-cli の版とも同じことを確かめる。

command -v git >/dev/null 2>&1 || { echo "git が無い"; exit 77; }
[ -e Daihon/.git ] || { echo "Daihon のサブモジュールが無い"; exit 77; }

# [package] の version を標準入力から読む
pkg_version() {
  awk '
    /^[[:space:]]*\[/ { insec = ($0 ~ /^[[:space:]]*\[package\][[:space:]]*$/); next }
    insec && /^[[:space:]]*version[[:space:]]*=/ {
      s = $0; sub(/^[^=]*=[[:space:]]*"/, "", s); sub(/".*$/, "", s); print s; exit
    }'
}

# daihon-core で始まる行の rev を読む
read_rev() {
  grep -E '^[[:space:]]*daihon-core' "$1" 2>/dev/null | head -n 1 \
    | sed -n -E 's/.*rev[[:space:]]*=[[:space:]]*"([^"]*)".*/\1/p'
}

r_sakka="$(read_rev Sakka/Cargo.toml)"
r_kantoku="$(read_rev Kantoku/crates/kantoku-core/Cargo.toml)"
if [ -z "${r_sakka}" ] || [ -z "${r_kantoku}" ]; then
  echo "NG: daihon-core の行に rev が無い（Sakka: '${r_sakka}'、Kantoku: '${r_kantoku}'）"
  exit 1
fi
if [ "${r_sakka}" != "${r_kantoku}" ]; then
  echo "NG: 2 つの rev が違う（Sakka: ${r_sakka}、Kantoku: ${r_kantoku}）"
  exit 1
fi
R="${r_sakka}"

git -C Daihon cat-file -e "${R}^{commit}" 2>/dev/null
c1=$?
if [ "${c1}" -ne 0 ]; then
  echo "NG: git -C Daihon cat-file -e \"${R}^{commit}\" の終了コードが ${c1}"
  exit 1
fi
git -C Daihon merge-base --is-ancestor "${R}" HEAD 2>/dev/null
c2=$?
if [ "${c2}" -ne 0 ]; then
  echo "NG: git -C Daihon merge-base --is-ancestor ${R} HEAD の終了コードが ${c2}"
  exit 1
fi

v_daihon="$(git -C Daihon show "${R}:Cargo.toml" 2>/dev/null | pkg_version)"
v_core="$(git -C Daihon show "${R}:crates/daihon-core/Cargo.toml" 2>/dev/null | pkg_version)"
v_sakka="$(pkg_version < Sakka/Cargo.toml)"
v_kantoku="$(pkg_version < Kantoku/crates/kantoku-cli/Cargo.toml)"

if [ -z "${v_daihon}" ] || [ -z "${v_core}" ]; then
  echo "NG: R の Cargo.toml の版が読めない（daihon: '${v_daihon}'、daihon-core: '${v_core}'）"
  exit 1
fi
if [ "${v_daihon}" != "${v_core}" ]; then
  echo "NG: R の daihon と daihon-core の版が違う（${v_daihon} と ${v_core}）"
  exit 1
fi
if [ "${v_sakka}" != "${v_daihon}" ]; then
  echo "NG: Sakka の版 '${v_sakka}' が Daihon の版 ${v_daihon} と違う"
  exit 1
fi
if [ "${v_kantoku}" != "${v_daihon}" ]; then
  echo "NG: kantoku-cli の版 '${v_kantoku}' が Daihon の版 ${v_daihon} と違う"
  exit 1
fi
echo "OK: R=${R}、版はどれも ${v_daihon}"
exit 0
