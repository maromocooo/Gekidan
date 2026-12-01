#!/usr/bin/env bash
# daihon-check: daemon-control/s3-c1
# def-hash: sha256:43df471c929297337681bc0d136128264095946b3c1845c61700978e6fb2ea5d
# 動いているデーモンに `kantoku daemon stop` をかけたあと `kantoku daemon status` を走らせ、
# 終了コード 3 で「停止中」と出る（プロセスも残っていない）ことを確かめる。
# 台本の手順は $HOME/Gekidan/.tmp/try-daemon を使うが、前の手順の残りに左右されないよう
# ここでは一時ディレクトリで起動してから止める。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "skip: kantoku コマンドが見つからない" >&2
  exit 77
fi

# Unix ソケットのパス長の上限（macOS は 104 バイト）に掛からないよう、短い /tmp を使う
WORK="$(mktemp -d /tmp/kd-s3c1.XXXXXX)" || {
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
  if [ -n "${PID}" ] && kill -0 "${PID}" 2>/dev/null; then
    kill "${PID}" 2>/dev/null || true
  fi
  rm -rf "${WORK}"
}
trap cleanup EXIT

fail() { echo "failed: $1" >&2; exit 1; }

# 前提: デーモンを起動して、動いていることとプロセス番号を確かめる
kantoku daemon start >/dev/null 2>&1
SC=$?
if [ "${SC}" -ne 0 ]; then
  echo "skip: 前提の kantoku daemon start が終了コード ${SC} で起動できない" >&2
  exit 77
fi
JSON="$(kantoku daemon status --json 2>/dev/null)"
JC=$?
[ "${JC}" -eq 0 ] || fail "起動後の daemon status --json の終了コードが ${JC}（期待は 0）"
PID="$(printf '%s\n' "$JSON" | sed -nE 's/.*"pid"[[:space:]]*:[[:space:]]*([0-9]+).*/\1/p' | head -n1)"
[ -n "${PID}" ] || fail "起動後の --json に pid が出ていない"

# 操作: stop のあと status
STOP_OUT="$(kantoku daemon stop 2>&1)"
STOP_CODE=$?
printf '%s\n' "$STOP_OUT"
[ "${STOP_CODE}" -eq 0 ] || fail "kantoku daemon stop の終了コードが ${STOP_CODE}（期待は 0）"

OUT="$(kantoku daemon status 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

[ "${CODE}" -eq 3 ] || fail "daemon status の終了コードが ${CODE}（期待は 3）"
printf '%s\n' "$OUT" | grep -q 'デーモン: 停止中' \
  || fail "出力に「デーモン: 停止中」がない"
printf '%s\n' "$OUT" | grep -qF "${WORK}/state" \
  || fail "出力の状態フォルダが KANTOKU_STATE_DIR（${WORK}/state）になっていない"

# JSON でも止まっていること（同じ終了コード 3、running=false、pid=null）
J2="$(kantoku daemon status --json 2>/dev/null)"
J2C=$?
[ "${J2C}" -eq 3 ] || fail "停止後の --json の終了コードが ${J2C}（期待は 3）"
printf '%s\n' "$J2" | grep -Eq '"running"[[:space:]]*:[[:space:]]*false' \
  || fail "停止後の --json の running が false になっていない"
printf '%s\n' "$J2" | grep -Eq '"pid"[[:space:]]*:[[:space:]]*null' \
  || fail "停止後の --json の pid が null になっていない"

# 起動していたプロセスが本当に終わっていること（少し待つ）
for _ in 1 2 3 4 5 6 7 8 9 10; do
  kill -0 "${PID}" 2>/dev/null || break
  sleep 0.3
done
if kill -0 "${PID}" 2>/dev/null; then
  fail "stop のあともデーモンのプロセス（pid ${PID}）が生きている"
fi

echo "ok: stop のあと status が終了コード 3、「デーモン: 停止中」（--json でも running=false、pid ${PID} は終了）"
exit 0
