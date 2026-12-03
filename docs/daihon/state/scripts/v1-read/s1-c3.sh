#!/usr/bin/env bash
# daihon-check: v1-read/s1-c3
# def-hash: sha256:804f9d0beab9705a11187327a52e13ec9d3b90e7e32972d39469c84950ac647a
# 見本の v1 台本（Daihon/examples）を一時ディレクトリに写して daihon status --json を走らせ、
# rio-herdr-cross-machine の s1-c1 の根拠（record.by）が legacy で、
# 元のファイル（record.evidence.source）が scenarios/01-rio-herdr-cross-machine.md と分かることを確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。元の examples を汚さないよう写しの上で実行する。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

if ! command -v daihon >/dev/null 2>&1; then
  echo "skip: daihon コマンドが見つからない" >&2
  exit 77
fi

# JSON の読み取りには python3 か jq を使う（どちらもなければ実行できない）
if command -v python3 >/dev/null 2>&1; then
  JSON_TOOL=python3
elif command -v jq >/dev/null 2>&1; then
  JSON_TOOL=jq
else
  echo "skip: python3 も jq も見つからない" >&2
  exit 77
fi

SRC="$ROOT/Daihon/examples"
if [ ! -f "$SRC/scenarios/01-rio-herdr-cross-machine.md" ]; then
  echo "skip: Daihon/examples/scenarios がない（サブモジュールが取得されていない）" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-v1read-s1c3.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/examples"
cd "$WORK/examples"

fail() { echo "failed: $1" >&2; exit 1; }

daihon status --json >"$WORK/status.json" 2>"$WORK/status.err"
CODE=$?
[ "$CODE" -eq 0 ] || { cat "$WORK/status.err" >&2; fail "daihon status --json の終了コードが ${CODE}（期待は 0）"; }

# rio-herdr-cross-machine / s1-c1 の record.by と record.evidence.source を取り出す
if [ "$JSON_TOOL" = python3 ]; then
  RESULT="$(python3 -I - "$WORK/status.json" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception as e:
    print("ERR\tJSON として読めない: %s" % e); sys.exit(0)
sc = next((s for s in data if isinstance(s, dict) and s.get("id") == "rio-herdr-cross-machine"), None)
if sc is None:
    print("ERR\trio-herdr-cross-machine がない"); sys.exit(0)
chk = None
for st in sc.get("steps") or []:
    for c in st.get("checks") or []:
        if c.get("id") == "s1-c1" and st.get("number") == 1:
            chk = c
if chk is None:
    print("ERR\ts1-c1 がない"); sys.exit(0)
rec = chk.get("record") or {}
ev = rec.get("evidence") or {}
print("OK\t%s\t%s" % (rec.get("by") or "", ev.get("source") or ""))
PY
)"
else
  RESULT="$(jq -r '
    (map(select(.id == "rio-herdr-cross-machine")) | first) as $sc
    | if $sc == null then "ERR\trio-herdr-cross-machine がない"
      else ([$sc.steps[]? | select(.number == 1) | .checks[]? | select(.id == "s1-c1")] | first) as $c
        | if $c == null then "ERR\ts1-c1 がない"
          else "OK\t\($c.record.by // "")\t\($c.record.evidence.source // "")" end
      end' "$WORK/status.json" 2>&1)" || fail "JSON として読めない: $RESULT"
fi

KIND="$(printf '%s' "$RESULT" | cut -f1)"
[ "$KIND" = OK ] || fail "$(printf '%s' "$RESULT" | cut -f2-)"

BY="$(printf '%s' "$RESULT" | cut -f2)"
SOURCE="$(printf '%s' "$RESULT" | cut -f3)"
echo "rio-herdr-cross-machine s1-c1: by=$BY source=$SOURCE"

[ "$BY" = legacy ] || fail "s1-c1 の根拠が legacy ではない: '$BY'"
[ "$SOURCE" = "scenarios/01-rio-herdr-cross-machine.md" ] \
  || fail "s1-c1 の元のファイルが scenarios/01-rio-herdr-cross-machine.md ではない: '$SOURCE'"

echo "ok: rio-herdr-cross-machine の s1-c1 の根拠は legacy（scenarios/01-rio-herdr-cross-machine.md）"
exit 0
