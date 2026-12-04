#!/usr/bin/env bash
# build-tools.sh がビルドした daihon・kantoku・sakka の場所を出す。
#   scripts/tools-dir.sh           → 実行ファイルのフォルダ（<置き場>/release）
#   scripts/tools-dir.sh --target  → 置き場（CARGO_TARGET_DIR、なければ clone の一番上の target）
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
target="${CARGO_TARGET_DIR:-${root}/target}"
case "${target}" in
  /*) ;;
  *) target="$(pwd)/${target}" ;; # cargo と同じく、相対の CARGO_TARGET_DIR は今いる場所から
esac

if [ "${1:-}" = "--target" ]; then
  printf '%s\n' "${target}"
else
  printf '%s\n' "${target}/release"
fi
