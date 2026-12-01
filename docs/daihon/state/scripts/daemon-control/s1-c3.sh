#!/usr/bin/env bash
# daihon-check: daemon-control/s1-c3
# def-hash: sha256:4401ae5a4d8505f0ca6fbeb234468aa16db9a345f3577db29ba663b7ac66f3c5
# 空の状態フォルダと DB を KANTOKU_STATE_DIR / KANTOKU_DB_PATH に向けてデーモンを 1 回起動し、
# 続けて `kantoku daemon start` をもう一度実行して `kantoku daemon status --json` を走らせ、
# 「すでに動いている」と出ること、pid が 1 回目と同じこと、2 本目のデーモンが立ち上がっていないことを確かめる。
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
WORK="$(mktemp -d /tmp/kd-s1c3.XXXXXX)" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}

mkdir -p "${WORK}/state" "${WORK}/LaunchAgents"
export KANTOKU_STATE_DIR="${WORK}/state"
export KANTOKU_DB_PATH="${WORK}/kantoku.db"
# 本物の launchd の登録には触らない（plist は一時ディレクトリ、launchctl は呼ばない）
export KANTOKU_LAUNCH_AGENTS_DIR="${WORK}/LaunchAgents"
export KANTOKU_LAUNCHCTL=none

PIDS=""
cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  if [ -f "${WORK}/state/kantokud.pid" ]; then
    p="$(tr -dc '0-9' < "${WORK}/state/kantokud.pid")"
    [ -n "$p" ] && PIDS="${PIDS} $p"
  fi
  # この一時ディレクトリを使うデーモンが残っていれば止める
  for p in ${PIDS} $(pgrep -f "daemon run .*${WORK}" 2>/dev/null); do
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "$p" 2>/dev/null || break
      sleep 0.3
    done
    kill "$p" 2>/dev/null || true
  done
  rm -rf "${WORK}"
}
trap cleanup EXIT

fail() { echo "failed: $1" >&2; exit 1; }

json_pid() {
  printf '%s\n' "$1" | sed -nE 's/.*"pid"[[:space:]]*:[[:space:]]*([0-9]+).*/\1/p' | head -n1
}

# 前提（s1-c1）: 止まっている
kantoku daemon status >/dev/null 2>&1
PRE=$?
[ "${PRE}" -eq 3 ] || fail "起動前の daemon status の終了コードが ${PRE}（期待は 3）"

# 前提（s1-c2）: 1 回目の起動で動き、pid が出る
kantoku daemon start >/dev/null 2>&1 || fail "1 回目の kantoku daemon start が失敗した"
JSON1="$(kantoku daemon status --json 2>/dev/null)" || fail "1 回目の daemon status --json の終了コードが 0 でない"
PID1="$(json_pid "$JSON1")"
[ -n "${PID1}" ] || fail "1 回目の status --json に pid が出ていない"
PIDS="${PIDS} ${PID1}"
kill -0 "${PID1}" 2>/dev/null || fail "1 回目の pid ${PID1} のプロセスが生きていない"

# このチェック（s1-c3）: もう一度起動する
START2_OUT="$(kantoku daemon start 2>&1)"
START2_CODE=$?
printf '%s\n' "$START2_OUT"
[ "${START2_CODE}" -eq 0 ] || fail "2 回目の kantoku daemon start の終了コードが ${START2_CODE}（期待は 0）"
printf '%s\n' "$START2_OUT" | grep -q "すでに動いて" \
  || fail "2 回目の kantoku daemon start に「すでに動いている」旨が出ていない"
printf '%s\n' "$START2_OUT" | grep -q "${PID1}" \
  || fail "2 回目の kantoku daemon start の表示に 1 回目の pid ${PID1} が出ていない"

JSON2="$(kantoku daemon status --json 2>/dev/null)"
CODE2=$?
printf '%s\n' "$JSON2"
[ "${CODE2}" -eq 0 ] || fail "2 回目の daemon status --json の終了コードが ${CODE2}（期待は 0）"
printf '%s\n' "$JSON2" | grep -Eq '"running"[[:space:]]*:[[:space:]]*true' \
  || fail "2 回目の --json の running が true になっていない"
PID2="$(json_pid "$JSON2")"
[ -n "${PID2}" ] || fail "2 回目の status --json に pid が出ていない"
PIDS="${PIDS} ${PID2}"
[ "${PID2}" = "${PID1}" ] || fail "pid が変わった（1 回目 ${PID1}、2 回目 ${PID2}）"
kill -0 "${PID2}" 2>/dev/null || fail "pid ${PID2} のプロセスが生きていない"

# 2 本目が立ち上がっていない（この状態フォルダを使うデーモンのプロセスは 1 本だけ）
if command -v pgrep >/dev/null 2>&1; then
  sleep 0.5
  N="$(pgrep -f "daemon run .*${WORK}" 2>/dev/null | wc -l | tr -d ' ')"
  [ "${N}" = "1" ] || fail "この状態フォルダのデーモンが ${N} 本動いている（期待は 1 本）"
fi

echo "ok: 2 回目の daemon start は「すでに動いています」と出て、status --json の pid は直前と同じ ${PID1}、デーモンは 1 本だけ"
exit 0
