#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s5-c1
# def-hash: sha256:6f44a0d60d151799a778b1c6d275f89a9b5c965bec907e9274c46f62c278fcef
# 空の一時フォルダで、作り直した daihon の `daihon init --v2 --project try-yaml`
# を実行してから `daihon validate` を実行し、init が終了コード 0、validate が
# 終了コード 0 で「エラー 0 件」と出ることを確かめる。
set -u
export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "SKIP: cargo が見つからない"
  exit 77
fi
if [ ! -f Daihon/Cargo.toml ]; then
  echo "SKIP: Daihon/Cargo.toml が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# daihon を作り直す（いまのコードで確かめる）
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

w="${d}/work"
mkdir -p "${w}"

(cd "${w}" && "${daihon}" init --v2 --project try-yaml) >"${d}/init.out" 2>&1
ic=$?
cat "${d}/init.out"
if [ "${ic}" -ne 0 ]; then
  echo "NG: daihon init --v2 --project try-yaml の終了コードが ${ic}"
  exit 1
fi

(cd "${w}" && "${daihon}" validate) >"${d}/validate.out" 2>&1
vc=$?
cat "${d}/validate.out"
if [ "${vc}" -ne 0 ]; then
  echo "NG: daihon validate の終了コードが ${vc}"
  exit 1
fi
if ! grep -q 'エラー 0 件' "${d}/validate.out"; then
  echo "NG: daihon validate の出力に「エラー 0 件」が無い"
  exit 1
fi

echo "OK: init は終了コード 0、validate は終了コード 0 で「エラー 0 件」と出た"
exit 0
