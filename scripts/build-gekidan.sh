#!/usr/bin/env bash
# 入口 gekidan を、この clone の gekidan/ からビルドする。
#
# - 置き場は build-tools.sh と同じ（scripts/tools-dir.sh が返すフォルダ）。daihon・kantoku・sakka と並んでできる。
# - Cargo.lock は変えない（--locked）。gekidan/ は自分のワークスペースを持つので、ルートに Cargo.toml は要らない。
# - 動かすときは daihon・kantoku・sakka を PATH に入れておく（gekidan status はそれらの --json を読むだけ）。
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
command -v cargo >/dev/null 2>&1 || {
  echo "cargo が見つかりません。Rust（https://rustup.rs）を入れてから、もう一度打ってください。" >&2
  exit 1
}

target="$("${root}/scripts/tools-dir.sh" --target)"
export CARGO_TARGET_DIR="${target}"
mkdir -p "${target}"

echo "==> gekidan をビルドしています"
(cd "${root}/gekidan" && cargo build --release --locked)

bin="${target}/release"
[ -x "${bin}/gekidan" ] || { echo "${bin}/gekidan ができていません" >&2; exit 1; }
echo "==> できました: ${bin}/gekidan"
