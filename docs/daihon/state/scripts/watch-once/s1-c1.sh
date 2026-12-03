#!/usr/bin/env bash
# daihon-check: watch-once/s1-c1
# def-hash: sha256:d09ed9bf31c609f5d7bce11c42efd3000a9031239d5ecc4c9e5a94c2f031c97e
# 再実行用スクリプト: kantoku watch --once が通ったチェックを根拠つきで残し、前の結果を history に移す
#
# カレントディレクトリはリポジトリ（Gekidan）のルート。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
EXAMPLE="$ROOT/Daihon/examples/v2"
SAMPLE_BIN="$ROOT/Daihon/examples/sample-project"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v python3 >/dev/null 2>&1 || { echo "python3 が見つからない" >&2; exit 77; }
[ -d "$EXAMPLE/daihon" ] || { echo "見本の台本がない: Daihon/examples/v2" >&2; exit 77; }
[ -x "$SAMPLE_BIN/sample-cli" ] || { echo "sample-cli がない: Daihon/examples/sample-project" >&2; exit 77; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-watch-once.XXXXXX")" || exit 77
trap 'rm -rf "$TMP"' EXIT
WORK="$TMP/try-watch"

# 準備: 見本を一時ディレクトリに写して git で base を作る
cp -R "$EXAMPLE" "$WORK" || exit 77
(
  cd "$WORK" &&
  git init -q &&
  git add -A &&
  git -c user.name=kantoku-verify -c user.email=verify@example.invalid -c commit.gpgsign=false commit -qm base
) || { echo "一時リポジトリの準備に失敗" >&2; exit 77; }

STATE="daihon/state/scenarios/session-start.json"
cp "$WORK/$STATE" "$TMP/before.json" || exit 77

START="$(date +%s)"
(
  cd "$WORK" &&
  PATH="$SAMPLE_BIN:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model --json
) >"$TMP/out.json" 2>"$TMP/err.log"
CODE=$?
END="$(date +%s)"

if [ "$CODE" -ne 0 ]; then
  echo "kantoku watch の終了コードが ${CODE}（期待は 0）" >&2
  tail -n 20 "$TMP/err.log" >&2
  exit 1
fi

python3 -I - "$TMP/before.json" "$WORK/$STATE" "$START" "$END" <<'PY'
import json, sys
from datetime import datetime

before_path, after_path, start, end = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
before = json.load(open(before_path, encoding="utf-8"))
after = json.load(open(after_path, encoding="utf-8"))

errors = []
for cid in ("s1-c1", "s1-c2"):
    try:
        prev = before["checks"][cid]["result"]
        prev_hist = before["checks"][cid].get("history", [])
        cur = after["checks"][cid]
        res = cur["result"]
    except (KeyError, TypeError) as e:
        errors.append(f"{cid}: 状態にチェックがない ({e})")
        continue
    if res.get("state") != "passed":
        errors.append(f"{cid}: state が {res.get('state')!r}（期待は passed）")
    if res.get("by") != "script":
        errors.append(f"{cid}: by が {res.get('by')!r}（期待は script）")
    ev = res.get("evidence") or {}
    if ev.get("exit_code") != 0:
        errors.append(f"{cid}: evidence.exit_code が {ev.get('exit_code')!r}（期待は 0）")
    if not ev.get("script"):
        errors.append(f"{cid}: evidence.script がない")
    try:
        at = datetime.fromisoformat(res["at"]).timestamp()
        if not (start - 2 <= at <= end + 2):
            errors.append(f"{cid}: at {res['at']} が今回の実行時刻ではない")
    except Exception as e:
        errors.append(f"{cid}: at を読めない ({e})")
    hist = cur.get("history") or []
    if prev not in hist:
        errors.append(f"{cid}: 前の結果（at={prev.get('at')}）が history にない")
    for h in prev_hist:
        if h not in hist:
            errors.append(f"{cid}: 以前の history の項目（at={h.get('at')}）が消えた")

if errors:
    for e in errors:
        print(e, file=sys.stderr)
    sys.exit(1)
print("s1-c1 と s1-c2 が by: script・exit_code: 0・今回の日時で記録され、前の結果は history に移った")
PY
