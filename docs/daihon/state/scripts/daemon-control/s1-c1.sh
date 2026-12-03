#!/usr/bin/env bash
# daihon-check: daemon-control/s1-c1
# def-hash: sha256:bd6f1e23a3efce3d830c58fa563b419927174a37519e0fbf289b58a5ce154d23
# 空の状態フォルダと DB を KANTOKU_STATE_DIR / KANTOKU_DB_PATH に向けて
# `kantoku daemon status` を走らせ、終了コード 3 で「停止中」と出ることを確かめる。
# 台本の手順は $HOME/Gekidan/.tmp/try-daemon を使うが、前の手順の残りに左右されないよう
# ここでは一時ディレクトリを使う（デーモンは起動しない）。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "skip: kantoku コマンドが見つからない" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kd-s1c1.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/state"
export KANTOKU_STATE_DIR="$WORK/state"
export KANTOKU_DB_PATH="$WORK/kantoku.db"

fail() { echo "failed: $1" >&2; exit 1; }

OUT="$(kantoku daemon status 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

[ "$CODE" -eq 3 ] || fail "終了コードが ${CODE}（期待は 3）"
printf '%s\n' "$OUT" | grep -q 'デーモン: 停止中' \
  || fail "出力に「デーモン: 停止中」がない"
printf '%s\n' "$OUT" | grep -qF "$WORK/state" \
  || fail "出力の状態フォルダが KANTOKU_STATE_DIR（$WORK/state）になっていない"

# JSON でも止まっていることを確かめる（同じ終了コード 3）
JSON="$(kantoku daemon status --json 2>/dev/null)"
JCODE=$?
[ "$JCODE" -eq 3 ] || fail "--json の終了コードが ${JCODE}（期待は 3）"
printf '%s\n' "$JSON" | grep -Eq '"running"[[:space:]]*:[[:space:]]*false' \
  || fail "--json の running が false になっていない"

echo "ok: 終了コード 3、「デーモン: 停止中」と出た（--json でも running=false）"
exit 0
