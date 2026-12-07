#!/usr/bin/env bash
# daihon-check: gekidan-version-up/s1-c2
# def-hash: sha256:ad0c41dd5fd7e462d09cd6351a8847dfd552b8e4cd5bca9441717959bf6d0af0
# 入口 gekidan をビルドし、--version・build-info・build-info --json の版が gekidan/Cargo.toml の版と同じかを確かめる。
# ビルドの置き場は毎回新しい一時フォルダ（CARGO_TARGET_DIR）にする。tools-dir.sh も同じ値を見る。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が無いので、この環境では確かめられない"
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので、この環境では確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
export CARGO_TARGET_DIR="${d}/target"

# <版>: gekidan/Cargo.toml の [package] の version
want="$(awk '
  /^\[/ { in_pkg = ($0 ~ /^\[package\][[:space:]]*$/) ; next }
  in_pkg && /^[[:space:]]*version[[:space:]]*=/ {
    v = $0
    sub(/^[^=]*=[[:space:]]*"/, "", v)
    sub(/".*$/, "", v)
    print v
    exit
  }
' gekidan/Cargo.toml)"
if [ -z "${want}" ]; then
  echo "NG: gekidan/Cargo.toml の [package] の version が読めない"
  exit 1
fi

scripts/build-gekidan.sh > "${d}/build.log" 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  tail -n 20 "${d}/build.log"
  echo "NG: scripts/build-gekidan.sh の終了コードが ${code}（0 でない）"
  exit 1
fi

G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: ビルドしたはずの gekidan が tools-dir.sh の場所に無い"
  exit 1
fi

fail=0

ver_out="$("${G}" --version 2>&1)"
ver_line="$(printf '%s\n' "${ver_out}" | head -n 1)"
if [ "${ver_line}" != "gekidan ${want}" ]; then
  echo "NG: --version の 1 行めが「${ver_line}」で、「gekidan ${want}」でない"
  fail=1
fi

bi_out="$("${G}" build-info 2>&1)"
bi_line="$(printf '%s\n' "${bi_out}" | head -n 1)"
if [ "${bi_line}" != "gekidan ${want}" ]; then
  echo "NG: build-info の 1 行めが「${bi_line}」で、「gekidan ${want}」でない"
  fail=1
fi

json_out="$("${G}" build-info --json 2>/dev/null)"
json_ver="$(printf '%s\n' "${json_out}" | jq -r '.version // empty' 2>/dev/null)"
if [ "${json_ver}" != "${want}" ]; then
  echo "NG: build-info --json の version が「${json_ver}」で、Cargo.toml の版「${want}」と違う"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi

echo "OK: ビルドの終了コード 0、--version・build-info の 1 行め・build-info --json の version がどれも ${want}"
exit 0
