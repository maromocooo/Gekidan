#!/usr/bin/env bash
# daihon-check: version-set-pin/s2-c1
# def-hash: sha256:00d6267c1b72c01c7a6a0b183d0527c3888e820793abcee43db3c855fad62d38
# Kantoku と Sakka の版が書いてある所を全部読み、どれも同じ値で 0.2.1 以上かを確かめる。
set -u

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので、この環境では確かめられない" >&2
  exit 77
fi

# Cargo.toml の [package] の version を読む
pkg_version() {
  awk '
    /^\[/ { inpkg = ($0 ~ /^\[package\][[:space:]]*$/); next }
    inpkg && /^[[:space:]]*version[[:space:]]*=/ {
      line = $0
      sub(/^[^=]*=[[:space:]]*"/, "", line)
      sub(/".*$/, "", line)
      print line
      exit
    }
  ' "${1}"
}

# Cargo.lock の name = "<名前>" の [[package]] の version を読む
lock_version() {
  awk -v want="${2}" '
    /^\[\[package\]\]/ { name = ""; next }
    /^name = / { v = $0; sub(/^name = "/, "", v); sub(/".*$/, "", v); name = v; next }
    /^version = / && name == want {
      v = $0; sub(/^version = "/, "", v); sub(/".*$/, "", v); print v; exit
    }
  ' "${1}"
}

ng=0
labels=()
values=()

add() {
  labels+=("${1}")
  values+=("${2}")
}

for c in crates/kantoku-cli crates/kantoku-core crates/kantoku-judge src-tauri; do
  f="Kantoku/${c}/Cargo.toml"
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
  add "${f} [package].version" "$(pkg_version "${f}")"
done

for n in kantoku-cli kantoku-core kantoku-judge kantoku-app; do
  add "Kantoku/Cargo.lock ${n}" "$(lock_version Kantoku/Cargo.lock "${n}")"
done

add "Kantoku/package.json .version" "$(jq -r '.version // empty' Kantoku/package.json)"
add "Kantoku/package-lock.json .version" "$(jq -r '.version // empty' Kantoku/package-lock.json)"
add "Kantoku/package-lock.json .packages[\"\"].version" "$(jq -r '.packages[""].version // empty' Kantoku/package-lock.json)"
add "Kantoku/src-tauri/tauri.conf.json .version" "$(jq -r '.version // empty' Kantoku/src-tauri/tauri.conf.json)"
add "Sakka/Cargo.toml [package].version" "$(pkg_version Sakka/Cargo.toml)"
add "Sakka/Cargo.lock sakka" "$(lock_version Sakka/Cargo.lock sakka)"

first="${values[0]}"
i=0
while [ "${i}" -lt "${#values[@]}" ]; do
  v="${values[${i}]}"
  l="${labels[${i}]}"
  echo "${l} = ${v}"
  if [ -z "${v}" ]; then
    echo "NG: ${l} の版が読めない"
    ng=1
  elif [ "${v}" != "${first}" ]; then
    echo "NG: ${l} の版 ${v} が ${labels[0]} の版 ${first} と違う"
    ng=1
  fi
  i=$((i + 1))
done

if [ "${ng}" -ne 0 ]; then
  exit 1
fi

# 版の番号として 0.2.1 以上か（semver: 0.2.1-xxx のような先行版は 0.2.1 より小さい）
ver_ge_021() {
  awk -v v="${1}" 'BEGIN {
    sub(/\+.*$/, "", v)
    pre = ""
    if (index(v, "-") > 0) { pre = substr(v, index(v, "-") + 1); v = substr(v, 1, index(v, "-") - 1) }
    n = split(v, a, ".")
    if (n < 1 || n > 3) exit 2
    for (k = 1; k <= 3; k++) { if (k > n) a[k] = 0; if (a[k] !~ /^[0-9]+$/) exit 2 }
    split("0.2.1", b, ".")
    for (k = 1; k <= 3; k++) {
      if (a[k] + 0 > b[k] + 0) exit 0
      if (a[k] + 0 < b[k] + 0) exit 1
    }
    if (pre != "") exit 1
    exit 0
  }'
}

ver_ge_021 "${first}"
rc=$?
if [ "${rc}" -eq 2 ]; then
  echo "NG: 版 ${first} を版の番号として読めない"
  exit 1
elif [ "${rc}" -ne 0 ]; then
  echo "NG: 版 ${first} が 0.2.1 より小さい"
  exit 1
fi

echo "OK: すべて ${first}（0.2.1 以上）"
exit 0
