#!/usr/bin/env bash
# daihon-check: deps-vuln-bump/s1-c2
# def-hash: sha256:02d581ab5279949355f22419e8c1712186eae13c819f89c512fd16539a5a2694
# Daihon・Kantoku・Sakka のそれぞれで `cargo metadata --format-version 1 --locked --offline` を実行し、
# 3 つとも終了コード 0 で、実行の前後で `git status --porcelain -- Cargo.lock` の出力が同じことを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

command -v cargo >/dev/null 2>&1 || { echo "cargo が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }

root="$(pwd)"
d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
for r in Daihon Kantoku Sakka; do
  dir="${root}/${r}"
  if [ ! -d "${dir}" ]; then
    echo "NG: ${r} のフォルダが無い"
    fail=1
    continue
  fi
  before="$(cd "${dir}" && git status --porcelain -- Cargo.lock 2>&1)"
  (cd "${dir}" && cargo metadata --format-version 1 --locked --offline >"${d}/${r}.out" 2>"${d}/${r}.err")
  code=$?
  after="$(cd "${dir}" && git status --porcelain -- Cargo.lock 2>&1)"
  if [ "${code}" -ne 0 ]; then
    echo "NG: ${r} で cargo metadata の終了コードが ${code}"
    tail -n 20 "${d}/${r}.err"
    fail=1
  else
    echo "OK: ${r} で cargo metadata の終了コードが 0"
  fi
  if [ "${before}" != "${after}" ]; then
    echo "NG: ${r} の Cargo.lock の git status が実行の前後で違う"
    echo "  前: [${before}]"
    echo "  後: [${after}]"
    fail=1
  else
    echo "OK: ${r} の Cargo.lock の git status が前後で同じ: [${before}]"
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
