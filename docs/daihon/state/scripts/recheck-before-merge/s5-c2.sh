#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s5-c2
# def-hash: sha256:937da8c1abef678b89eb88b05f4f1f63034828dd00410cf76e57f99e753f167a
# 見本の台本（Daihon/examples/v2）の写しで、見張りが初めて `sample-cli list` を呼んだときに
# 人の確認 done-notify/s2-c2 に「落ちた」の記録を付ける偽物を置いて修正ループを --json で回し、
# 終了コード 0・newly_failed が空・human_recorded に done-notify/s2-c2 があることを確かめる。
set -u

ROOT="$PWD"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for c in daihon kantoku git jq; do
  command -v "$c" >/dev/null 2>&1 || { echo "必要な道具がない: $c"; exit 77; }
done
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "見本の台本がない"; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "見本の試験台がない"; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s5c2.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

FIX="$WORK/fix.json"
ERR="$WORK/err.txt"
fail() {
  echo "落ちた: $*"
  echo "--- fix.json（needs_model を除く） ---"; jq 'del(.needs_model)' "$FIX" 2>/dev/null || cat "$FIX" 2>/dev/null
  echo "--- 標準エラー（末尾） ---"; tail -n 20 "$ERR" 2>/dev/null
  exit 1
}

# s5-c1 と同じ偽物: 1 回目の `list` のときだけ done-notify/s2-c2 に人の「落ちた」を記録してから本物に渡す
TOOLS="$WORK/tools"
mkdir -p "$TOOLS" || exit 77
printf '%s\n' '#!/bin/sh' \
  'if [ "$1" = list ] && [ ! -f "$TRY_ROOT/human-marked" ]; then touch "$TRY_ROOT/human-marked"; (cd "$TRY_ROOT" && daihon check done-notify s2-c2 --fail --reason "本文の文字が小さい" > /dev/null 2>&1); fi' \
  "exec \"$SAMPLE/sample-cli\" \"\$@\"" > "$TOOLS/sample-cli-human" || exit 77
chmod +x "$TOOLS/sample-cli-human" || exit 77

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try" || exit 77
cd "$WORK/try" || exit 77
git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base || exit 77
mkdir -p bin && cp "$TOOLS/sample-cli-human" bin/sample-cli || exit 77

TRY_ROOT="$PWD" SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$SAMPLE:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker 'cmd:touch fixed.txt' --json >"$FIX" 2>"$ERR"
rc=$?

# kantoku fix の終了コードが 0
[ "$rc" -eq 0 ] || fail "kantoku fix の終了コードが 0 でない: $rc"

jq -e . "$FIX" >/dev/null 2>&1 || fail "fix.json が JSON として読めない"

# 文字列でも {id: ...} / {scenario, check} の形でも id を取り出す
ids() { jq -r --arg k "$1" '.[$k] // [] | .[] | if type == "object" then (.id // ((.scenario // "") + "/" + (.check // ""))) else . end' "$FIX"; }

# newly_failed が空
jq -e '.newly_failed | type == "array" and length == 0' "$FIX" >/dev/null \
  || fail "newly_failed が空でない: $(jq -c '.newly_failed' "$FIX")"

# human_recorded に done-notify/s2-c2 がある
jq -e '.human_recorded | type == "array"' "$FIX" >/dev/null \
  || fail "human_recorded が配列で出ていない: $(jq -c '.human_recorded' "$FIX")"
ids human_recorded | grep -Fxq "done-notify/s2-c2" \
  || fail "human_recorded に done-notify/s2-c2 がない: $(jq -c '.human_recorded' "$FIX")"

echo "通った: 終了コード 0、newly_failed は空、human_recorded に done-notify/s2-c2"
exit 0
