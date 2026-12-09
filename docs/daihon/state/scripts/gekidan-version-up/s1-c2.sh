#!/usr/bin/env bash
# daihon-check: gekidan-version-up/s1-c2
# def-hash: sha256:11535a2df96544f40b1d519ecbe0b5f4b000134f8a3aa0617537180acc32a83a
# 入口 gekidan を自分用のビルドの置き場（.tmp/gekidan-target）でビルドし、
# --version・build-info の 1 行め・build-info --json の version が gekidan/Cargo.toml の版と同じかを確かめる。
# 置き場は定義どおりの場所を使い、この回で新しく作ったときだけ終わりに片づける。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
command -v cargo >/dev/null 2>&1 || { echo "cargo が無いので、この環境では確かめられない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無いので、この環境では確かめられない"; exit 77; }

ROOT="$(pwd)"
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"

had_tmp=1; [ -d "${ROOT}/.tmp" ] || had_tmp=0
had_target=1; [ -d "${CARGO_TARGET_DIR}" ] || had_target=0

d="$(mktemp -d)"
cleanup() {
  rm -rf "${d}"
  if [ "${had_target}" -eq 0 ]; then rm -rf "${CARGO_TARGET_DIR}"; fi
  if [ "${had_tmp}" -eq 0 ]; then rmdir "${ROOT}/.tmp" 2>/dev/null; fi
  return 0
}
trap cleanup EXIT

# <版>: gekidan/Cargo.toml の [package] の version
want="$(awk '
  /^\[/ { in_pkg = ($0 ~ /^\[package\][[:space:]]*$/); next }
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
  echo "NG: ビルドしたはずの gekidan が tools-dir.sh の場所（${G}）に無い"
  exit 1
fi

fail=0

"${G}" --version > "${d}/ver.out" 2>&1
ver_line="$(head -n 1 "${d}/ver.out")"
if [ "${ver_line}" != "gekidan ${want}" ]; then
  echo "NG: --version の 1 行めが「${ver_line}」で、「gekidan ${want}」でない"
  fail=1
fi

"${G}" build-info > "${d}/bi.out" 2>&1
bi_line="$(head -n 1 "${d}/bi.out")"
if [ "${bi_line}" != "gekidan ${want}" ]; then
  echo "NG: build-info の 1 行めが「${bi_line}」で、「gekidan ${want}」でない"
  fail=1
fi

"${G}" build-info --json > "${d}/bi.json" 2>/dev/null
json_ver="$(jq -r '.version // empty' "${d}/bi.json" 2>/dev/null)"
if [ "${json_ver}" != "${want}" ]; then
  echo "NG: build-info --json の version が「${json_ver}」で、Cargo.toml の版「${want}」と違う"
  fail=1
fi

[ "${fail}" -eq 0 ] || exit 1

echo "OK: ビルドの終了コード 0、--version・build-info の 1 行め・build-info --json の version がどれも ${want}"
exit 0
