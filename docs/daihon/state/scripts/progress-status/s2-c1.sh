#!/usr/bin/env bash
# daihon-check: progress-status/s2-c1
# def-hash: sha256:0a0c169c6374a57a0813d252cf868a3584845b4d03d262e8be0ea62388dee138
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写して daihon status --json を走らせ、
# done-notify の s1-c2 の根拠が script（daihon/state/scripts/done-notify/s1-c2.sh、終了コード 0）、
# s1-c3 の根拠が judge（確率 0.97）と JSON から読み取れることを確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

if ! command -v daihon >/dev/null 2>&1; then
  echo "skip: daihon コマンドが見つからない" >&2
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "skip: jq が見つからない（JSON を読めない）" >&2
  exit 77
fi

SRC="$ROOT/Daihon/examples/v2"
if [ ! -d "$SRC" ]; then
  echo "skip: Daihon/examples/v2 がない（サブモジュールが取得されていない）" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-status-s2c1.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-status"
cd "$WORK/try-status"

daihon status --json >"$WORK/out.json" 2>"$WORK/err.txt"
CODE=$?

fail() {
  echo "failed: $1" >&2
  echo "--- stderr ---" >&2
  cat "$WORK/err.txt" >&2
  exit 1
}

[ "$CODE" -eq 0 ] || fail "終了コードが ${CODE}（期待は 0）"
jq -e 'type == "object"' "$WORK/out.json" >/dev/null 2>&1 || fail "標準出力が JSON のオブジェクトになっていない"

# done-notify の Step 1 にあるチェックの記録（record）を取り出す
record() {
  jq -c --arg id "$1" '
    [ .scenarios[]? | select(.id == "done-notify")
      | .steps[]? | select(.number == 1)
      | .checks[]? | select(.id == $id) | .record ] | .[0]
  ' "$WORK/out.json"
}

R2="$(record s1-c2)"
R3="$(record s1-c3)"
echo "done-notify s1-c2: $R2"
echo "done-notify s1-c3: $R3"

[ -n "$R2" ] && [ "$R2" != "null" ] || fail "done-notify の s1-c2 の記録が JSON にない"
[ -n "$R3" ] && [ "$R3" != "null" ] || fail "done-notify の s1-c3 の記録が JSON にない"

printf '%s' "$R2" | jq -e '.by == "script"' >/dev/null \
  || fail "s1-c2 の根拠が script になっていない"
printf '%s' "$R2" | jq -e '.evidence.script == "daihon/state/scripts/done-notify/s1-c2.sh"' >/dev/null \
  || fail "s1-c2 のスクリプトのパスが daihon/state/scripts/done-notify/s1-c2.sh になっていない"
printf '%s' "$R2" | jq -e '.evidence.exit_code == 0' >/dev/null \
  || fail "s1-c2 のスクリプトの終了コードが 0 になっていない"

printf '%s' "$R3" | jq -e '.by == "judge"' >/dev/null \
  || fail "s1-c3 の根拠が judge になっていない"
printf '%s' "$R3" | jq -e '.evidence.probability == 0.97' >/dev/null \
  || fail "s1-c3 の確率が 0.97 になっていない"

echo "ok: done-notify の s1-c2 は script（done-notify/s1-c2.sh、終了コード 0）、s1-c3 は judge（確率 0.97）"
exit 0
