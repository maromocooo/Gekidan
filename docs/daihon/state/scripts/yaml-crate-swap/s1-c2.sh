#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s1-c2
# def-hash: sha256:ac3aaf604e3b0d80881736a5014c549b2c8d2fffec1035fc62c5d2a7b5d3d843
# Daihon で cargo metadata --locked --offline が通り、Cargo.lock が変わらず、
# daihon と daihon-core の rust_version がどちらも null であることを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

command -v cargo >/dev/null 2>&1 || { echo "cargo が無い" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無い" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }
[ -d Daihon ] || { echo "Daihon フォルダが無い" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cd Daihon || exit 77

before="$(git status --porcelain -- Cargo.lock)" || { echo "git status に失敗" >&2; exit 1; }

cargo metadata --format-version 1 --locked --offline >"${d}/full.json" 2>"${d}/full.err"
code=$?

after="$(git status --porcelain -- Cargo.lock)" || { echo "git status に失敗" >&2; exit 1; }

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: cargo metadata --locked --offline の終了コードが ${code}" >&2
  cat "${d}/full.err" >&2
  fail=1
else
  echo "OK: cargo metadata --locked --offline の終了コードは 0"
fi

if [ "${before}" != "${after}" ]; then
  echo "NG: Cargo.lock の git status が前後で違う" >&2
  echo "前: ${before}" >&2
  echo "後: ${after}" >&2
  fail=1
else
  echo "OK: Cargo.lock の git status は前後で同じ"
fi

if ! cargo metadata --no-deps --offline --format-version 1 >"${d}/nodeps.json" 2>"${d}/nodeps.err"; then
  echo "NG: cargo metadata --no-deps が失敗" >&2
  cat "${d}/nodeps.err" >&2
  exit 1
fi

jq -r '.packages[] | "\(.name)\t\(.rust_version)"' "${d}/nodeps.json"

for p in daihon daihon-core; do
  n="$(jq --arg p "${p}" '[.packages[] | select(.name == $p)] | length' "${d}/nodeps.json")"
  if [ "${n}" -lt 1 ]; then
    echo "NG: パッケージ ${p} が見つからない" >&2
    fail=1
    continue
  fi
  nonnull="$(jq --arg p "${p}" '[.packages[] | select(.name == $p) | select(.rust_version != null)] | length' "${d}/nodeps.json")"
  if [ "${nonnull}" -ne 0 ]; then
    echo "NG: ${p} の rust_version が null ではない" >&2
    fail=1
  else
    echo "OK: ${p} の rust_version は null"
  fi
done

exit "${fail}"
