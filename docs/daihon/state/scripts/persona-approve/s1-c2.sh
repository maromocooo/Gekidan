#!/usr/bin/env bash
# daihon-check: persona-approve/s1-c2
# def-hash: sha256:6b43059edced8722eaed0c38bc1c5a98bde44dcb0ed771cf747e23b094d4f31f
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写し、s1-c1 の続きとして
# daihon approve persona two-machine-dev → daihon status を走らせ、
# 終了コード 0、ペルソナの欄で @two-machine-dev が「承認済み」、
# daihon/state/approvals.json の two-machine-dev の "at" が今の日時（実行の前後数秒以内）になることを確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。台本の手順の ~/Gekidan/.tmp/try-persona の代わりに mktemp を使う。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

if ! command -v daihon >/dev/null 2>&1; then
  echo "skip: daihon コマンドが見つからない" >&2
  exit 77
fi

SRC="$ROOT/Daihon/examples/v2"
if [ ! -d "$SRC" ]; then
  echo "skip: Daihon/examples/v2 がない（サブモジュールが取得されていない）" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-persona-s1c2.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

fail() { echo "failed: $1" >&2; exit 1; }

# ISO 8601（例: 2026-12-02T03:21:02+09:00 / ...Z）をエポック秒にする。読めなければ空。
to_epoch() {
  local s="$1" t
  t="$(printf '%s' "$s" | sed -E 's/\.[0-9]+//; s/Z$/+0000/; s/([+-][0-9]{2}):([0-9]{2})$/\1\2/')"
  date -j -f '%Y-%m-%dT%H:%M:%S%z' "$t" +%s 2>/dev/null && return 0
  date -d "$s" +%s 2>/dev/null && return 0
  return 0
}

# approvals.json から指定ペルソナの指定キーの値を取り出す（"name": { ... "key": "value" ... }）
json_field() {
  local file="$1" name="$2" key="$3"
  awk -v name="\"$name\"" -v key="\"$key\"" '
    index($0, name) && /:[[:space:]]*\{/ { on = 1; next }
    on && /\}/ { exit }
    on && index($0, key) {
      line = $0
      sub(/^[^:]*:[[:space:]]*"/, "", line)
      sub(/".*$/, "", line)
      print line
      exit
    }
  ' "$file"
}

cp -R "$SRC" "$WORK/try-persona"
cd "$WORK/try-persona"
APPROVALS="daihon/state/approvals.json"

# s1-c1 の状態（前提）: 写した直後の記録を控えておく
[ -f "$APPROVALS" ] || fail "$APPROVALS がない"
OLD_AT="$(json_field "$APPROVALS" two-machine-dev at)"
OLD_HASH="$(json_field "$APPROVALS" two-machine-dev hash)"
daihon status >/dev/null 2>&1 || fail "前提の daihon status が失敗した"

# 操作: approve のあと status
T0="$(date +%s)"
APPROVE_OUT="$(daihon approve persona two-machine-dev 2>&1)"
APPROVE_CODE=$?
T1="$(date +%s)"
printf '%s\n' "$APPROVE_OUT"
[ "$APPROVE_CODE" -eq 0 ] || fail "daihon approve persona two-machine-dev の終了コードが ${APPROVE_CODE}（期待は 0）"

OUT="$(daihon status 2>&1)"
CODE=$?
printf '%s\n' "$OUT"
[ "$CODE" -eq 0 ] || fail "daihon status の終了コードが ${CODE}（期待は 0）"

# 「ペルソナ」の見出しから次の空行までを取り出す
SECTION="$(printf '%s\n' "$OUT" | awk '
  /^ペルソナ[[:space:]]*$/ { on = 1; next }
  on && /^[[:space:]]*$/   { exit }
  on                       { print }
')"
[ -n "$SECTION" ] || fail "「ペルソナ」の欄がない"

TWO="$(printf '%s\n' "$SECTION" | grep -E '^[[:space:]]*@two-machine-dev[[:space:]]' || true)"
[ -n "$TWO" ] || fail "ペルソナの欄に @two-machine-dev の行がない"
printf '%s\n' "$TWO" | grep -q '— 承認済み' \
  || fail "@two-machine-dev が「承認済み」になっていない: $TWO"
printf '%s\n' "$TWO" | grep -q '承認後に変更あり' \
  && fail "@two-machine-dev がまだ「承認後に変更あり」: $TWO"

# approvals.json の two-machine-dev の日時が今の日時か
NEW_AT="$(json_field "$APPROVALS" two-machine-dev at)"
NEW_HASH="$(json_field "$APPROVALS" two-machine-dev hash)"
[ -n "$NEW_AT" ] || fail "$APPROVALS に two-machine-dev の at がない"
[ "$NEW_AT" != "$OLD_AT" ] || fail "two-machine-dev の at が前のまま: $NEW_AT"
[ -n "$NEW_HASH" ] && [ "$NEW_HASH" != "$OLD_HASH" ] \
  || fail "two-machine-dev の hash が今の中身に更新されていない: $NEW_HASH"

NEW_EPOCH="$(to_epoch "$NEW_AT")"
if [ -z "$NEW_EPOCH" ]; then
  echo "skip: date で日時 $NEW_AT を読めない（この環境では比べられない）" >&2
  exit 77
fi
SLACK=5
if [ "$NEW_EPOCH" -lt $((T0 - SLACK)) ] || [ "$NEW_EPOCH" -gt $((T1 + SLACK)) ]; then
  fail "two-machine-dev の at ($NEW_AT = $NEW_EPOCH) が実行時刻 [$T0, $T1] の前後 ${SLACK} 秒に入っていない"
fi

echo "ok: approve と status は終了コード 0、@two-machine-dev は承認済み、approvals.json の at は ${NEW_AT}（実行時刻）"
exit 0
