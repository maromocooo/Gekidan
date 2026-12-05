#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s1-c2
# def-hash: sha256:e912c1368e966543f468c3791f1648da4422811585a52a099762aaacdbbf06af
# Daihon で cargo metadata --locked --offline が通り、Cargo.lock が変わらず、
# daihon・daihon-core の rust_version が 1.89 であることを確かめる。

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからない"
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからない"
  exit 77
fi
if [ ! -d Daihon ]; then
  echo "NG: Daihon のフォルダが無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cd Daihon || { echo "NG: Daihon に移れない"; exit 1; }

before="$(git status --porcelain -- Cargo.lock 2>&1)"

cargo metadata --format-version 1 --locked --offline >"${d}/meta.json" 2>"${d}/meta.err"
code=$?

after="$(git status --porcelain -- Cargo.lock 2>&1)"

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: cargo metadata --locked --offline の終了コードが ${code} （0 ではない）: $(tail -n 3 "${d}/meta.err" | tr '\n' ' ')"
  fail=1
fi

if [ "${before}" != "${after}" ]; then
  echo "NG: 実行の前後で git status --porcelain -- Cargo.lock の出力が変わった（前: '${before}' 後: '${after}'）"
  fail=1
fi

if ! cargo metadata --no-deps --offline --format-version 1 >"${d}/nodeps.json" 2>"${d}/nodeps.err"; then
  echo "NG: cargo metadata --no-deps --offline が失敗した: $(tail -n 3 "${d}/nodeps.err" | tr '\n' ' ')"
  exit 1
fi

jq -r '.packages[] | "\(.name)\t\(.rust_version // "null")"' "${d}/nodeps.json" >"${d}/list.tsv"
echo "packages:"
cat "${d}/list.tsv"

for pkg in daihon daihon-core; do
  rv="$(awk -F '\t' -v p="${pkg}" '$1 == p { print $2; exit }' "${d}/list.tsv")"
  if [ -z "${rv}" ]; then
    echo "NG: パッケージ ${pkg} が packages に無い"
    fail=1
  elif [ "${rv}" != "1.89" ] && [ "${rv}" != "1.89.0" ]; then
    echo "NG: ${pkg} の rust_version が ${rv} （1.89 ではない）"
    fail=1
  fi
done

exit "${fail}"
