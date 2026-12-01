#!/usr/bin/env bash
# daihon-check: watch-once/s2-c2
# def-hash: sha256:4eec6c657f0488fa928d82e9eeece5103fa01d1c6b2d5d718ab699c6ad70e1e0
# 再実行用スクリプト: PATH を絞ると確かめられないチェックが skipped と報告され、状態は直前のまま変わらない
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
KANTOKU_BIN="$(command -v kantoku)"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-watch-once-s2c2.XXXXXX")" || exit 77
trap 'rm -rf "$TMP"' EXIT
WORK="$TMP/try-watch"
FAKE_BIN="$TMP/fake-bin"
STATE_REL="daihon/state/scenarios/session-start.json"

# 準備 1（s1-c1）: 見本を一時ディレクトリに写して git で base を作り、本物の sample-cli で見張る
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

# 準備 2（s2-c1）: 必ず終了コード 1 を返す偽の sample-cli で見張る（終了コードは問わない）
mkdir -p "$FAKE_BIN" &&
printf '#!/bin/sh\nexit 1\n' >"$FAKE_BIN/sample-cli" &&
chmod +x "$FAKE_BIN/sample-cli" || exit 77
(
  cd "$WORK" &&
  PATH="$FAKE_BIN:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model
) >"$TMP/s2-out.log" 2>"$TMP/s2-err.log"

[ -f "$WORK/$STATE_REL" ] || { echo "準備のあとに $STATE_REL がない" >&2; exit 1; }
cp "$WORK/$STATE_REL" "$TMP/before.json" || exit 1

# 操作: PATH を /usr/bin:/bin に絞って見張る（sample-cli が見つからない環境）
(
  cd "$WORK" &&
  env PATH=/usr/bin:/bin "$KANTOKU_BIN" watch --root . --once --scenario session-start --force --no-model --json
) >"$TMP/s3-out.json" 2>"$TMP/s3-err.log"
WATCH_CODE=$?
echo "kantoku watch（PATH を絞ったもの）の終了コード: $WATCH_CODE"

python3 -I - "$TMP/s3-out.json" "$TMP/before.json" "$WORK/$STATE_REL" <<'PY'
import json, sys

out_path, before_path, after_path = sys.argv[1:4]
errors = []

try:
    out = json.load(open(out_path, encoding="utf-8"))
except Exception as e:
    print(f"--json の出力を読めない ({e})", file=sys.stderr)
    sys.exit(1)

checks = {c.get("check"): c for c in out.get("checks", []) if isinstance(c, dict)}
for cid in ("s1-c1", "s1-c2"):
    c = checks.get(cid)
    if c is None:
        errors.append(f"{cid}: 出力の checks にない")
        continue
    if c.get("result") != "skipped":
        errors.append(f"{cid}: result が {c.get('result')!r}（期待は skipped）")
    if "この環境では実行できない" not in (c.get("summary") or ""):
        errors.append(f"{cid}: summary に「この環境では実行できない」がない: {c.get('summary')!r}")

try:
    before = json.load(open(before_path, encoding="utf-8"))
    after = json.load(open(after_path, encoding="utf-8"))
except Exception as e:
    print(f"session-start.json を読めない ({e})", file=sys.stderr)
    sys.exit(1)

for cid in ("s1-c1", "s1-c2"):
    b = (before.get("checks") or {}).get(cid)
    a = (after.get("checks") or {}).get(cid)
    if b is None:
        errors.append(f"{cid}: 直前の session-start.json にない")
    elif a != b:
        errors.append(f"{cid}: session-start.json の結果が変わった: {json.dumps(b, ensure_ascii=False)} -> {json.dumps(a, ensure_ascii=False)}")

if errors:
    for e in errors:
        print(e, file=sys.stderr)
    sys.exit(1)

states = ", ".join(f"{cid}={(after['checks'][cid].get('result') or {}).get('state')}" for cid in ("s1-c1", "s1-c2"))
print(f"s1-c1 と s1-c2 は skipped と報告され、session-start.json は直前のまま（{states}）")
PY
