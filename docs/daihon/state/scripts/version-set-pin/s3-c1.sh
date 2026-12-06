#!/usr/bin/env bash
# daihon-check: version-set-pin/s3-c1
# def-hash: sha256:9a556b46d081f1f837b959c4deb8d6a7b560da807d3bc3875267ec6b12776a8a
# Sakka と Kantoku で cargo metadata --locked --offline が通り、Cargo.lock が書き換わらないことを確かめる
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo > /dev/null 2>&1; then
  echo "cargo が見つからない（この環境では実行できない）"
  exit 77
fi

for p in Sakka Kantoku; do
  if [ ! -f "${p}/Cargo.lock" ] || [ ! -f "${p}/Cargo.toml" ]; then
    echo "NG: ${p}/Cargo.lock か ${p}/Cargo.toml が無い"
    exit 1
  fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp "Sakka/Cargo.lock" "${d}/Sakka.lock"
cp "Kantoku/Cargo.lock" "${d}/Kantoku.lock"

fail=0
for p in Sakka Kantoku; do
  (cd "${p}" && cargo metadata --locked --offline --format-version 1 > /dev/null 2> "${d}/${p}.err")
  code=$?
  if [ "${code}" -ne 0 ]; then
    msg="$(grep -m1 -i 'error' "${d}/${p}.err" | tr -d '\r')"
    echo "NG: ${p} で cargo metadata --locked --offline の終了コードが ${code}（${msg}）"
    fail=1
  fi
  if ! cmp -s "${p}/Cargo.lock" "${d}/${p}.lock"; then
    echo "NG: ${p}/Cargo.lock の中身が写しと違う"
    fail=1
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: Sakka と Kantoku の cargo metadata が終了コード 0 で、Cargo.lock は写しと同じ"
exit 0
