#!/usr/bin/env bash
# daihon-check: app-separate-db/s1-c2
# def-hash: sha256:90256be4213e46d0ac4640b393b1dde799a20758f750f18d068b40018f8914b6
# Kantoku の画面（npm run build）とデスクトップのアプリ（cargo build）がどちらも終了コード 0 でビルドできるかを確かめる。
# リポジトリを汚さないよう、Kantoku を一時フォルダに写し（node_modules・target・dist は除く）、
# 写した先をリポジトリのルートと同じ形にして、チェックの手順をそのまま踏む。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

for t in node npm cargo tar; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "この環境には ${t} がない" >&2
    exit 77
  fi
done

if [ ! -f Kantoku/package.json ] || [ ! -f Kantoku/src-tauri/Cargo.toml ]; then
  echo "Kantoku/package.json か Kantoku/src-tauri/Cargo.toml がない" >&2
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# Kantoku を写す（ビルドの残りは持ち込まない）
if ! tar -C . --exclude='Kantoku/node_modules' --exclude='Kantoku/target' --exclude='Kantoku/dist' \
     -cf - Kantoku | tar -C "${d}" -xf -; then
  echo "Kantoku を一時フォルダに写せなかった" >&2
  exit 77
fi

# 前提: 依存を入れる（README の npm install にあたる。チェックの期待ではない）
if ! (cd "${d}/Kantoku" && npm ci --no-audit --no-fund >"${d}/npm-ci.log" 2>&1); then
  echo "npm ci で依存を入れられなかった（ネットワークかキャッシュがない）" >&2
  tail -20 "${d}/npm-ci.log" >&2
  exit 77
fi

cd "${d}" || exit 77

# 操作 1: cd Kantoku && npm run build
(cd Kantoku && npm run build) >"${d}/npm-build.log" 2>&1
npm_code=$?
echo "npm run build の終了コード: ${npm_code}"
if [ "${npm_code}" -ne 0 ]; then
  tail -40 "${d}/npm-build.log" >&2
  exit 1
fi

# 操作 2: リポジトリのルートで cargo build --manifest-path Kantoku/src-tauri/Cargo.toml
cargo build --manifest-path Kantoku/src-tauri/Cargo.toml >"${d}/cargo-build.log" 2>&1
cargo_code=$?
echo "cargo build の終了コード: ${cargo_code}"
if [ "${cargo_code}" -ne 0 ]; then
  tail -40 "${d}/cargo-build.log" >&2
  exit 1
fi

echo "どちらも終了コード 0"
exit 0
