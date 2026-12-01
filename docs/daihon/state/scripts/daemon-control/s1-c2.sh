#!/usr/bin/env bash
# daihon-check: daemon-control/s1-c2
# def-hash: sha256:42ade47e200a2d261ea57b852306a27cdbb6a40f3c06fbf63f06dc0461e53890
# 空の状態フォルダと DB を KANTOKU_STATE_DIR / KANTOKU_DB_PATH に向けて
# `kantoku daemon start` のあと `kantoku daemon status --json` を走らせ、
# 終了コード 0 で running=true とプロセス番号（生きているプロセス）が出ることを確かめる。
# 台本の手順は $HOME/Gekidan/.tmp/try-daemon を使うが、前の手順の残りに左右されないよう
# ここでは一時ディレクトリを使い、最後にデーモンを止めて片づける。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "skip: kantoku コマンドが見つからない" >&2
  exit 77
fi

# Unix ソケットのパス長の上限（macOS は 104 バイト）に掛からないよう、短い /tmp を使う
WORK="$(mktemp -d /tmp/kd-s1c2.XXXXXX)" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}

mkdir -p "${WORK}/state" "${WORK}/LaunchAgents"
export KANTOKU_STATE_DIR="${WORK}/state"
export KANTOKU_DB_PATH="${WORK}/kantoku.db"
# 本物の launchd の登録には触らない（plist は一時ディレクトリ、launchctl は呼ばない）
export KANTOKU_LAUNCH_AGENTS_DIR="${WORK}/LaunchAgents"
export KANTOKU_LAUNCHCTL=none

PID=""
cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  if [ -f "${WORK}/state/kantokud.pid" ]; then
    p="$(tr -dc '0-9' < "${WORK}/state/kantokud.pid")"
    [ -n "$p" ] && PID="${PID:-$p}"
  fi
  if [ -n "${PID}" ]; then
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "${PID}" 2>/dev/null || break
      sleep 0.3
    done
    kill "${PID}" 2>/dev/null || true
  fi
  rm -rf "${WORK}"
}
trap cleanup EXIT

fail() { echo "failed: $1" >&2; exit 1; }

# 前提（s1-c1）: 止まっている
kantoku daemon status >/dev/null 2>&1
PRE=$?
[ "${PRE}" -eq 3 ] || fail "起動前の daemon status の終了コードが ${PRE}（期待は 3）"

START_OUT="$(kantoku daemon start 2>&1)"
START_CODE=$?
printf '%s\n' "$START_OUT"
[ "${START_CODE}" -eq 0 ] || fail "kantoku daemon start の終了コードが ${START_CODE}（期待は 0）"

JSON="$(kantoku daemon status --json 2>/dev/null)"
CODE=$?
printf '%s\n' "$JSON"

[ "${CODE}" -eq 0 ] || fail "daemon status --json の終了コードが ${CODE}（期待は 0）"
printf '%s\n' "$JSON" | grep -Eq '"running"[[:space:]]*:[[:space:]]*true' \
  || fail "--json の running が true になっていない"

PID="$(printf '%s\n' "$JSON" | sed -nE 's/.*"pid"[[:space:]]*:[[:space:]]*([0-9]+).*/\1/p' | head -n1)"
[ -n "${PID}" ] && [ "${PID}" -gt 0 ] 2>/dev/null || fail "--json に pid（正の整数）が出ていない"

kill -0 "${PID}" 2>/dev/null || fail "pid ${PID} のプロセスが生きていない"

printf '%s\n' "$JSON" | grep -qF "\"socket_path\": \"${WORK}/state/kantokud.sock\"" \
  || fail "socket_path が KANTOKU_STATE_DIR（${WORK}/state）の下になっていない"

if [ -f "${WORK}/state/kantokud.pid" ]; then
  FILE_PID="$(tr -dc '0-9' < "${WORK}/state/kantokud.pid")"
  [ "${FILE_PID}" = "${PID}" ] || fail "pid ファイル（${FILE_PID}）と --json の pid（${PID}）が違う"
fi

echo "ok: daemon start のあと status --json が終了コード 0、running=true、pid ${PID}（生きている）"
exit 0
