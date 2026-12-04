#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s3-c4
# def-hash: sha256:6ce5a4eeb7c3393aa02be0b12fc70f9969d1fe982ddd6ca2c8a418bc4a83e77e
# Daihon を作り直し（cargo build --release --offline --locked）、Kantoku のフォルダで
# daihon validate を実行して、終了コード 0 で、V2- で始まる指摘も
# 「YAML front matter の構文エラー」も出ないことを確かめる。
set -u
export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "SKIP: cargo が見つからない"
  exit 77
fi
if [ ! -f Daihon/Cargo.toml ] || [ ! -d Kantoku ]; then
  echo "SKIP: Daihon/Cargo.toml か Kantoku のフォルダが無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# daihon を作り直す（いまのコードの daihon で確かめる）
(cd Daihon && cargo build --release --offline --locked --bin daihon) >"${d}/build.log" 2>&1
bc=$?
if [ "${bc}" -ne 0 ]; then
  tail -n 30 "${d}/build.log"
  echo "NG: daihon の作り直し（cargo build）の終了コードが ${bc}"
  exit 1
fi
daihon="$(pwd)/Daihon/target/release/daihon"
if [ ! -x "${daihon}" ]; then
  echo "NG: 作り直した daihon が見つからない"
  exit 1
fi

(cd Kantoku && "${daihon}" validate) >"${d}/validate.out" 2>&1
vc=$?
cat "${d}/validate.out"

ng=0
if [ "${vc}" -ne 0 ]; then
  echo "NG: daihon validate の終了コードが ${vc}"
  ng=1
else
  echo "OK: daihon validate の終了コードは 0"
fi

if grep -E 'V2-[A-Z]' "${d}/validate.out" >/dev/null; then
  echo "NG: V2- で始まる指摘が出ている"
  grep -E 'V2-[A-Z]' "${d}/validate.out"
  ng=1
else
  echo "OK: V2- で始まる指摘は無い"
fi

if grep -F 'YAML front matter の構文エラー' "${d}/validate.out" >/dev/null; then
  echo "NG: 「YAML front matter の構文エラー」の指摘が出ている"
  grep -F 'YAML front matter の構文エラー' "${d}/validate.out"
  ng=1
else
  echo "OK: 「YAML front matter の構文エラー」の指摘は無い"
fi

exit "${ng}"
