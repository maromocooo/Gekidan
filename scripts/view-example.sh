#!/usr/bin/env bash
# 見本の写し（.quick-start/example/）の台本のページを見る（README の Quick start の続き）。
#
#   scripts/view-example.sh                     → .quick-start/view.html に 1 枚の HTML を書き出し、場所を出して終わる（ポートは使わない）
#   scripts/view-example.sh --serve [--port N]  → ボタンで記録できるページ（daihon view --serve）を 127.0.0.1 で出す
#                                                  （既定の番号は daihon view と同じ 8787。このプロセスを止めればページも止まる）
#
# - 先に scripts/watch-example.sh で見本の写しを作っておく。
# - daihon は scripts/build-tools.sh がビルドしたものを使う（PATH には頼らない）。
# - 見本の原本と、clone の中の追跡しているファイルは変えない。
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
bin="$("${root}/scripts/tools-dir.sh")"
work="${root}/.quick-start/example"
out="${root}/.quick-start/view.html"

usage() {
  cat <<'EOF'
使い方:
  scripts/view-example.sh                     見本のページを .quick-start/view.html に書き出す（見るだけ）
  scripts/view-example.sh --serve [--port N]  見本のページを 127.0.0.1 で出す（ボタンで記録できる。Ctrl-C で止まる）
EOF
}

serve=0
port=""
while [ $# -gt 0 ]; do
  case "$1" in
    --serve) serve=1 ;;
    --port)
      [ $# -ge 2 ] || { echo "--port には番号を付けてください。" >&2; usage >&2; exit 2; }
      port="$2"
      shift
      ;;
    --port=*) port="${1#--port=}" ;;
    -h | --help) usage; exit 0 ;;
    *) echo "知らない指定です: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done
if [ -n "${port}" ]; then
  [ "${serve}" -eq 1 ] || { echo "--port は --serve と一緒に使います。" >&2; usage >&2; exit 2; }
  case "${port}" in
    '' | *[!0-9]*) echo "--port の番号が数ではありません: ${port}" >&2; exit 2 ;;
  esac
fi

[ -x "${bin}/daihon" ] || {
  echo "${bin}/daihon がありません。先に scripts/build-tools.sh を打ってください。" >&2
  exit 1
}
[ -d "${work}/daihon" ] || {
  echo "見本の写し（.quick-start/example/）がまだありません。先に scripts/watch-example.sh を打ってください。" >&2
  exit 1
}

if [ "${serve}" -eq 1 ]; then
  cd "${work}"
  # exec で置き換えるので、このスクリプトのプロセス番号を止めればページも止まる
  if [ -n "${port}" ]; then
    exec "${bin}/daihon" view --workdir . --serve --port "${port}"
  else
    exec "${bin}/daihon" view --workdir . --serve
  fi
fi

(cd "${work}" && "${bin}/daihon" view --workdir . --out "${out}") >/dev/null
echo "==> 見本のページを書き出しました: ${out#"${root}/"}（ブラウザで開いてください。ボタンで記録するページは scripts/view-example.sh --serve）"
