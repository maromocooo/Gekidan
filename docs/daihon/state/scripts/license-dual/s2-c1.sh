#!/usr/bin/env bash
# daihon-check: license-dual/s2-c1
# def-hash: sha256:d2ad8ec25a76bf2ced1ab6154019fb14018397094deee8a3043f75d77a9a51bb
# Daihon・Kantoku・Sakka で cargo metadata を実行し、パッケージの数と
# license（MIT OR Apache-2.0）と license_file（null）を確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
command -v cargo >/dev/null 2>&1 || { echo "cargo が無い"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
total=0
for repo in Daihon:2 Kantoku:4 Sakka:1; do
  name="${repo%%:*}"
  want="${repo##*:}"
  if [ ! -d "${name}" ]; then
    echo "NG: フォルダが無い: ${name}"
    fail=1
    continue
  fi
  out="${d}/${name}.json"
  if ! (cd "${name}" && cargo metadata --no-deps --offline --format-version 1) >"${out}" 2>"${d}/${name}.err"; then
    echo "NG: cargo metadata が失敗した: ${name}"
    cat "${d}/${name}.err"
    fail=1
    continue
  fi
  echo "== ${name}"
  jq -r '.packages[] | "\(.name)\t\(.license)\t\(.license_file)"' "${out}"
  n="$(jq '.packages | length' "${out}")"
  total=$((total + n))
  if [ "${n}" != "${want}" ]; then
    echo "NG: ${name} のパッケージの数が ${n}（期待は ${want}）"
    fail=1
  fi
  bad="$(jq -r '.packages[] | select(.license != "MIT OR Apache-2.0" or .license_file != null) | .name' "${out}")"
  if [ -n "${bad}" ]; then
    echo "NG: ${name} で license か license_file が期待と違う: ${bad}"
    fail=1
  fi
done

if [ "${total}" != "7" ]; then
  echo "NG: パッケージの合計が ${total}（期待は 7）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 7 つのパッケージがどれも license = MIT OR Apache-2.0、license_file = null"
exit 0
