#!/usr/bin/env bash
# daihon-check: ci-record-pin/s1-c1
# def-hash: sha256:888d5b8fd9e04bf25940c4b8a326d225e95852fdf5e8dfda559adbfa409469f3
# Sakka と Kantoku が daihon-core で指す rev が同じで、Daihon の履歴にあり、
# その commit の crates/daihon-core に run_checked があることを確かめる。

for f in Sakka/Cargo.toml Kantoku/crates/kantoku-core/Cargo.toml; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done
if [ ! -e Daihon/.git ]; then
  echo "NG: Daihon が git のリポジトリになっていない"
  exit 1
fi

read_rev() {
  grep -E '^daihon-core' "$1" | head -n 1 | sed -nE 's/.*rev[[:space:]]*=[[:space:]]*"([^"]*)".*/\1/p'
}

sakka_rev="$(read_rev Sakka/Cargo.toml)"
kantoku_rev="$(read_rev Kantoku/crates/kantoku-core/Cargo.toml)"

if [ -z "${sakka_rev}" ]; then
  echo "NG: Sakka/Cargo.toml の daihon-core の行に rev が無い"
  exit 1
fi
if [ -z "${kantoku_rev}" ]; then
  echo "NG: Kantoku/crates/kantoku-core/Cargo.toml の daihon-core の行に rev が無い"
  exit 1
fi

fail=0
if [ "${sakka_rev}" != "${kantoku_rev}" ]; then
  echo "NG: 2 つの rev が違う（Sakka=${sakka_rev} Kantoku=${kantoku_rev}）"
  fail=1
fi

R="${sakka_rev}"

git -C Daihon cat-file -e "${R}^{commit}" 2>/dev/null
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: git -C Daihon cat-file -e ${R}^{commit} の終了コードが ${code}"
  fail=1
fi

git -C Daihon merge-base --is-ancestor "${R}" HEAD 2>/dev/null
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: git -C Daihon merge-base --is-ancestor ${R} HEAD の終了コードが ${code}"
  fail=1
fi

git -C Daihon grep -q run_checked "${R}" -- crates/daihon-core 2>/dev/null
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: git -C Daihon grep -q run_checked ${R} -- crates/daihon-core の終了コードが ${code}（その commit の daihon-core に run_checked が無い）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: rev=${R} は 2 つで同じで、3 つのコマンドがどれも 0"
exit 0
