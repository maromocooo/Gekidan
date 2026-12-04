#!/usr/bin/env bash
# daihon・kantoku・sakka を、この clone の中のサブモジュールからビルドする（README の Quick start）。
#
# - 置き場は CARGO_TARGET_DIR があればそこ、なければ clone の一番上の target/（git で無視している）。
#   3 つとも同じ置き場の release/ にできるので、置き場を残せば 2 回目からは変わった所だけがビルドされる。
# - Cargo.lock は変えない（--locked）。clone の中の追跡しているファイルは変わらない。
# - PATH や手で張ったリンクには頼らない。できた場所は scripts/tools-dir.sh で分かる。
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
command -v cargo >/dev/null 2>&1 || {
  echo "cargo が見つかりません。Rust（https://rustup.rs）を入れてから、もう一度打ってください。" >&2
  exit 1
}

target="$("${root}/scripts/tools-dir.sh" --target)"
export CARGO_TARGET_DIR="${target}"
mkdir -p "${target}"

build() { # $1 = サブモジュールのフォルダ、残りは cargo build に足す引数
  local dir="$1"
  shift
  [ -f "${root}/${dir}/Cargo.toml" ] || {
    echo "${dir}/ が空です。git clone --recurse-submodules で取り直すか、git submodule update --init を打ってください。" >&2
    exit 1
  }
  echo "==> ${dir} をビルドしています"
  (cd "${root}/${dir}" && cargo build --release --locked "$@")
}

build Daihon
build Kantoku -p kantoku-cli # 画面のあるアプリ（src-tauri）は作らない。Linux でも追加の部品なしで通る
build Sakka

bin="${target}/release"
for b in daihon kantoku sakka; do
  [ -x "${bin}/${b}" ] || { echo "${bin}/${b} ができていません" >&2; exit 1; }
done
echo "==> できました: ${bin}/{daihon,kantoku,sakka}"
