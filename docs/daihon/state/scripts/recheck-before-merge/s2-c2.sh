#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s2-c2
# def-hash: sha256:56caa37e2cb80cbb65a0df39ee34d882a4b2255573108ed4cb95f95c78e65a5f
# 見本の台本（Daihon/examples/v2）の写しで、開発役が `list` だけ何も出さない偽物の
# sample-cli を置く修正ループを --json で回し、merge・newly_failed・already_failed・
# needs_model を確かめる。
set -u

ROOT="$PWD"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for c in kantoku git jq; do
  command -v "$c" >/dev/null 2>&1 || { echo "必要な道具がない: $c"; exit 77; }
done
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "見本の台本がない"; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "見本の試験台がない"; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s2c2.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

FIX="$WORK/fix.json"
ERR="$WORK/err.txt"
fail() {
  echo "落ちた: $*"
  echo "--- fix.json ---"; cat "$FIX" 2>/dev/null
  echo "--- 標準エラー ---"; cat "$ERR" 2>/dev/null
  exit 1
}

# s2-c1 と同じ偽物: `list` だけ何も出さない sample-cli と、それを bin/ に置く開発役
TOOLS="$WORK/tools"
mkdir -p "$TOOLS" || exit 77
printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/sample-cli" "$@"\n' "$SAMPLE" > "$TOOLS/sample-cli-no-list" || exit 77
chmod +x "$TOOLS/sample-cli-no-list" || exit 77
printf 'mkdir -p bin\ncp "%s/sample-cli-no-list" bin/sample-cli\n' "$TOOLS" > "$TOOLS/break-list.sh" || exit 77

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try" || exit 77
cd "$WORK/try" || exit 77
git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base || exit 77

SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$SAMPLE:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh $TOOLS/break-list.sh" --json >"$FIX" 2>"$ERR"
rc=$?

# kantoku fix の終了コードが 0 でない
[ "$rc" -ne 0 ] || fail "終了コードが 0（merge しないなら 0 でないはず）"

jq -e . "$FIX" >/dev/null 2>&1 || fail "fix.json が JSON として読めない"

# 文字列でも {id: ...} の形でも id を取り出す
ids() { jq -r --arg k "$1" '.[$k] // [] | .[] | if type == "object" then (.id // ((.scenario // "") + "/" + (.check // ""))) else . end' "$FIX"; }

# merge が "blocked"
merge=$(jq -c '.merge' "$FIX")
[ "$merge" = '"blocked"' ] || fail "merge が \"blocked\" でない: $merge"

# newly_failed が session-start/s1-c2 だけ
jq -e '.newly_failed | type == "array"' "$FIX" >/dev/null || fail "newly_failed が配列でない"
newly=$(ids newly_failed)
[ "$newly" = "session-start/s1-c2" ] || fail "newly_failed が session-start/s1-c2 だけでない: $(echo $newly)"

# already_failed が空
jq -e '.already_failed | type == "array" and length == 0' "$FIX" >/dev/null \
  || fail "already_failed が空でない: $(jq -c '.already_failed' "$FIX")"

# needs_model に session-handoff/s1-c1 がある
ids needs_model | grep -Fxq "session-handoff/s1-c1" \
  || fail "needs_model に session-handoff/s1-c1 がない: $(jq -c '.needs_model' "$FIX")"

echo "通った: 終了コード ${rc}、merge は blocked、newly_failed は session-start/s1-c2 だけ、already_failed は空、needs_model に session-handoff/s1-c1"
exit 0
