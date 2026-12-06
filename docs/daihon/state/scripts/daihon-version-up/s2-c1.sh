#!/usr/bin/env bash
# daihon-check: daihon-version-up/s2-c1
# def-hash: sha256:867551ce2622144b91d24507d3b7ac2b44d222a2b4358ab683f683d30acfeedf
# Daihon/Cargo.lock を写してから cargo metadata --locked --offline を走らせ、
# 終了コードが 0 で、Cargo.lock が写しと同じ中身のままかを確かめる。

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないので実行できない"
  exit 77
fi
if [ ! -f "Daihon/Cargo.lock" ]; then
  echo "NG: Daihon/Cargo.lock がない"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp "Daihon/Cargo.lock" "${d}/Cargo.lock" || { echo "NG: Daihon/Cargo.lock を写せない"; exit 1; }

(cd Daihon && cargo metadata --locked --offline --format-version 1 > /dev/null 2> "${d}/err.txt")
code=$?

ok=0
if [ "${code}" -ne 0 ]; then
  sed -n '1,5p' "${d}/err.txt"
  echo "NG: cargo metadata --locked --offline の終了コードが ${code} で 0 でない"
  ok=1
fi

if ! cmp -s "Daihon/Cargo.lock" "${d}/Cargo.lock"; then
  echo "NG: Daihon/Cargo.lock の中身が写しと違う（書き換わった）"
  ok=1
fi

if [ "${ok}" -eq 0 ]; then
  echo "OK: 終了コード 0、Daihon/Cargo.lock は写しと同じ"
fi
exit "${ok}"
