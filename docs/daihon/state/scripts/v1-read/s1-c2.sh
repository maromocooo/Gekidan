#!/usr/bin/env bash
# daihon-check: v1-read/s1-c2
# def-hash: sha256:ecdd068b3aa9d0a4d75a6a4fe0bb54c5430b0e81952e4cd71cbc4295bd3e6cbc
# 見本の v1 台本（Daihon/examples）を一時ディレクトリに写して daihon status を走らせ、
# rio-herdr-cross-machine が「止まっている」、sample-project-workflow が「未検証」と出ることを確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。元の examples を汚さないよう写しの上で実行する。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

if ! command -v daihon >/dev/null 2>&1; then
  echo "skip: daihon コマンドが見つからない" >&2
  exit 77
fi

SRC="$ROOT/Daihon/examples"
if [ ! -d "$SRC/scenarios" ]; then
  echo "skip: Daihon/examples/scenarios がない（サブモジュールが取得されていない）" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-v1read-s1c2.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/examples"
cd "$WORK/examples"

OUT="$(daihon status 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

fail() { echo "failed: $1" >&2; exit 1; }

[ "$CODE" -eq 0 ] || fail "daihon status の終了コードが ${CODE}（期待は 0）"

# シナリオの見出し行: "  [P0] <id>  <状態>  <1 行>"
line_of() {
  printf '%s\n' "$OUT" | grep -E "^[[:space:]]*\[P[0-9]+\][[:space:]]+$1[[:space:]]" | head -n 1
}

RIO="$(line_of rio-herdr-cross-machine)"
SAMPLE="$(line_of sample-project-workflow)"

[ -n "$RIO" ] || fail "rio-herdr-cross-machine の行がない"
[ -n "$SAMPLE" ] || fail "sample-project-workflow の行がない"

printf '%s\n' "$RIO" | grep -Eq "rio-herdr-cross-machine[[:space:]]+止まっている([[:space:]]|$)" \
  || fail "rio-herdr-cross-machine が「止まっている」になっていない: $RIO"
printf '%s\n' "$SAMPLE" | grep -Eq "sample-project-workflow[[:space:]]+未検証([[:space:]]|$)" \
  || fail "sample-project-workflow が「未検証」になっていない: $SAMPLE"

echo "ok: rio-herdr-cross-machine は止まっている、sample-project-workflow は未検証"
exit 0
