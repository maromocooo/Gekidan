#!/usr/bin/env bash
# daihon-check: originals-one-place/s1-c1
# def-hash: sha256:81cca6b5c3c458f3580169841b0abdd95aa92e4938384c7e0110ff4fa2c3155b
# Sakka と kantoku-core が指す daihon-core の rev が同じで、Daihon の履歴にあり、
# その commit に originals.rs と lib.rs の `pub mod originals;` があるかを確かめる。

read_rev() {
  grep -E '^[[:space:]]*daihon-core' "$1" | head -n 1 | sed -nE 's/.*rev[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p'
}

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

rs="$(read_rev Sakka/Cargo.toml)"
rk="$(read_rev Kantoku/crates/kantoku-core/Cargo.toml)"

if [ -z "${rs}" ]; then
  echo "NG: Sakka/Cargo.toml の daihon-core の行に rev が無い"
  exit 1
fi
if [ -z "${rk}" ]; then
  echo "NG: Kantoku/crates/kantoku-core/Cargo.toml の daihon-core の行に rev が無い"
  exit 1
fi
if [ "${rs}" != "${rk}" ]; then
  echo "NG: rev が違う（Sakka=${rs} / kantoku-core=${rk}）"
  exit 1
fi
R="${rs}"

fail=0
if ! git -C Daihon cat-file -e "${R}^{commit}" 2>/dev/null; then
  echo "NG: git -C Daihon cat-file -e \"${R}^{commit}\" が 0 で終わらない"
  fail=1
fi
if ! git -C Daihon merge-base --is-ancestor "${R}" HEAD 2>/dev/null; then
  echo "NG: git -C Daihon merge-base --is-ancestor ${R} HEAD が 0 で終わらない"
  fail=1
fi
if ! git -C Daihon cat-file -e "${R}:crates/daihon-core/src/originals.rs" 2>/dev/null; then
  echo "NG: rev ${R} に crates/daihon-core/src/originals.rs が無い（cat-file -e が 0 で終わらない）"
  fail=1
fi
lib="$(git -C Daihon show "${R}:crates/daihon-core/src/lib.rs" 2>/dev/null)"
if ! printf '%s\n' "${lib}" | grep -qE '^[[:space:]]*pub mod originals;'; then
  echo "NG: rev ${R} の crates/daihon-core/src/lib.rs に pub mod originals; の行が無い"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: rev=${R}、3 つのコマンドは 0、lib.rs に pub mod originals; がある"
exit 0
