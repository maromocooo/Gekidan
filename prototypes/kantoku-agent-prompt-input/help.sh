#!/usr/bin/env bash
# p3・p4: codex と agy の版とヘルプを取る（モデルは呼ばない。サインインも確かめない）。
#   help.sh [<出力先>]   既定は results/help/
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${1:-$HERE/results/help}"
export PATH="$HOME/Gekidan/.tools/bin:$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
mkdir -p "$OUT"
run() { # <ファイル名> <コマンド…>  標準入力は空。出力のホームは $HOME に
  local f="$OUT/$1"; shift
  { echo "\$ $*"; "$@" < /dev/null 2>&1; echo "[exit=$?]"; } | sed "s#$HOME#\$HOME#g" > "$f"
}
run codex-version.txt   codex --version
run codex-exec-help.txt codex exec --help
run agy-version.txt     agy --version
run agy-help.txt        agy --help
{ sw_vers; uname -sr; } > "$OUT/os.txt" 2>&1
echo "$OUT"
