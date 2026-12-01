#!/usr/bin/env bash
# daihon-check: watch-once/s2-c1
# def-hash: sha256:9d30171528f41289cf6cfb20c483aa6994d5649a35a1162d8e873de2a71f56c7
# 再実行用スクリプト: 落ちたチェックが理由の 1 行と exit_code つきで残り、daihon status で「止まっている」と出る
#
# カレントディレクトリはリポジトリ（Gekidan）のルート。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
EXAMPLE="$ROOT/Daihon/examples/v2"
SAMPLE_BIN="$ROOT/Daihon/examples/sample-project"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v python3 >/dev/null 2>&1 || { echo "python3 が見つからない" >&2; exit 77; }
[ -d "$EXAMPLE/daihon" ] || { echo "見本の台本がない: Daihon/examples/v2" >&2; exit 77; }
[ -x "$SAMPLE_BIN/sample-cli" ] || { echo "sample-cli がない: Daihon/examples/sample-project" >&2; exit 77; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-watch-once-s2c1.XXXXXX")" || exit 77
trap 'rm -rf "$TMP"' EXIT
WORK="$TMP/try-watch"
FAKE_BIN="$TMP/fake-bin"

# 準備（s1-c1 の続き）: 見本を一時ディレクトリに写して git で base を作り、本物の sample-cli で 1 回見張る
cp -R "$EXAMPLE" "$WORK" || exit 77
(
  cd "$WORK" &&
  git init -q &&
  git add -A &&
  git -c user.name=kantoku-verify -c user.email=verify@example.invalid -c commit.gpgsign=false commit -qm base
) || { echo "一時リポジトリの準備に失敗" >&2; exit 77; }

(
  cd "$WORK" &&
  PATH="$SAMPLE_BIN:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model --json
) >"$TMP/s1-out.json" 2>"$TMP/s1-err.log" || {
  echo "前提の見張り（本物の sample-cli）が失敗した" >&2
  tail -n 20 "$TMP/s1-err.log" >&2
  exit 1
}

# 操作: 必ず終了コード 1 を返す偽の sample-cli を前に置いて見張る
mkdir -p "$FAKE_BIN" &&
printf '#!/bin/sh\nexit 1\n' >"$FAKE_BIN/sample-cli" &&
chmod +x "$FAKE_BIN/sample-cli" || exit 77

(
  cd "$WORK" &&
  PATH="$FAKE_BIN:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model
) >"$TMP/s2-out.log" 2>"$TMP/s2-err.log"
WATCH_CODE=$?
echo "kantoku watch（偽の sample-cli）の終了コード: $WATCH_CODE"

(cd "$WORK" && daihon status) >"$TMP/status.txt" 2>"$TMP/status-err.log" || {
  echo "daihon status が失敗した" >&2
  tail -n 20 "$TMP/status-err.log" >&2
  exit 1
}

python3 -I - "$WORK/daihon/state/scenarios/session-start.json" "$TMP/status.txt" <<'PY'
import json, re, sys

state_path, status_path = sys.argv[1], sys.argv[2]
errors = []

try:
    data = json.load(open(state_path, encoding="utf-8"))
    res = data["checks"]["s1-c1"]["result"]
except Exception as e:
    print(f"session-start.json の s1-c1 を読めない ({e})", file=sys.stderr)
    sys.exit(1)

if res.get("state") != "failed":
    errors.append(f"s1-c1: state が {res.get('state')!r}（期待は failed）")
ev = res.get("evidence") or {}
if ev.get("exit_code") != 1:
    errors.append(f"s1-c1: evidence.exit_code が {ev.get('exit_code')!r}（期待は 1）")
reason = ev.get("summary") or ev.get("reason") or ""
if not isinstance(reason, str) or not reason.strip():
    errors.append("s1-c1: evidence に理由（summary）がない")
elif "\n" in reason.strip():
    errors.append(f"s1-c1: 理由が 1 行ではない: {reason!r}")

status = open(status_path, encoding="utf-8").read()
line = next((l for l in status.splitlines() if re.search(r"\]\s+session-start\s", l)), None)
if line is None:
    errors.append("daihon status に session-start の行がない")
elif "止まっている" not in line:
    errors.append(f"daihon status の session-start が「止まっている」ではない: {line.strip()}")

if errors:
    for e in errors:
        print(e, file=sys.stderr)
    sys.exit(1)
print(f"s1-c1 は failed・exit_code 1・理由「{reason.strip()}」、daihon status: {line.strip()}")
PY
