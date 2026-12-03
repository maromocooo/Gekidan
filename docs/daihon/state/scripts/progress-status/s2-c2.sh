#!/usr/bin/env bash
# daihon-check: progress-status/s2-c2
# def-hash: sha256:71dcf20ade85dbda464d4ab7dcdc569230d188bf47906441a8ba4f4ff883ddcc
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写して daihon status --json を走らせ、
# done-notify の s1-c1 が土台確認済み（by = human）、session-start の s1-c1 の
# 前の記録（history）に by = model / actor = claude が残っていると JSON から読み取れることを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-status-s2c2.XXXXXX")" || {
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

# 指定シナリオの Step 1 にある s1-c1 のチェックを取り出す
check_of() {
  jq -c --arg sc "$1" '
    [ .scenarios[]? | select(.id == $sc)
      | .steps[]? | select(.number == 1)
      | .checks[]? | select(.id == "s1-c1") ] | .[0]
  ' "$WORK/out.json"
}

DN="$(check_of done-notify)"
SS="$(check_of session-start)"
echo "done-notify s1-c1 foundation: $(printf '%s' "$DN" | jq -c '{foundation_confirmed, foundation: (.foundation // null | if . then {state, by, actor} else null end)}' 2>/dev/null)"
echo "session-start s1-c1 history: $(printf '%s' "$SS" | jq -c '[.history[]? | {state, by, actor}]' 2>/dev/null)"

[ -n "$DN" ] && [ "$DN" != "null" ] || fail "done-notify の s1-c1 が JSON にない"
[ -n "$SS" ] && [ "$SS" != "null" ] || fail "session-start の s1-c1 が JSON にない"

# done-notify s1-c1: 土台確認済み（人が確かめた）
printf '%s' "$DN" | jq -e '.foundation != null' >/dev/null \
  || fail "done-notify の s1-c1 に土台確認の記録がない"
printf '%s' "$DN" | jq -e '.foundation.by == "human"' >/dev/null \
  || fail "done-notify の s1-c1 の土台確認の根拠が human になっていない"
printf '%s' "$DN" | jq -e '.foundation.state == "passed"' >/dev/null \
  || fail "done-notify の s1-c1 の土台確認が passed になっていない"
printf '%s' "$DN" | jq -e '.foundation_confirmed == true' >/dev/null \
  || fail "done-notify の s1-c1 が土台確認済み（foundation_confirmed = true）になっていない"

# session-start s1-c1: 前の記録として model（claude）が残っている
printf '%s' "$SS" | jq -e '[.history[]? | select(.by == "model" and .actor == "claude")] | length >= 1' >/dev/null \
  || fail "session-start の s1-c1 の前の記録に model（claude）が残っていない"

echo "ok: done-notify の s1-c1 は土台確認済み（human）、session-start の s1-c1 の前の記録に model（claude）がある"
exit 0
