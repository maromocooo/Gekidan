#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s2-c1
# def-hash: sha256:c18e5c2f4a3638418e1b5d680767bdbd826f02b82fdbb043b6f924b700189a34
# 見本の台本（Daihon/examples/v2）の写しで、開発役が `list` だけ何も出さない偽物の
# sample-cli を置く修正ループを回し、「merge しない」と新しく落ちたチェックを確かめる。
set -u

ROOT="$PWD"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for c in kantoku git jq awk; do
  command -v "$c" >/dev/null 2>&1 || { echo "必要な道具がない: $c"; exit 77; }
done
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "見本の台本がない"; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "見本の試験台がない"; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s2c1.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

OUT="$WORK/out.txt"
fail() { echo "落ちた: $*"; echo "--- kantoku fix の出力 ---"; cat "$OUT" 2>/dev/null; exit 1; }

# `list` だけ何も出さない偽物の sample-cli と、それを bin/ に置く開発役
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
  --worker "cmd:sh $TOOLS/break-list.sh" >"$OUT" 2>&1
rc=$?

# 終了コードが 0 でない
[ "$rc" -ne 0 ] || fail "終了コードが 0（merge しないなら 0 でないはず）"

# 「落ちていたチェックが通りました」のあと、最後に「merge しない」
pass_line=$(grep -n '落ちていたチェックが通りました' "$OUT" | head -1 | cut -d: -f1)
[ -n "$pass_line" ] || fail "「落ちていたチェックが通りました」が出ない"
last=$(grep -v '^[[:space:]]*$' "$OUT" | tail -1)
case "$last" in
  *'merge しない'*) ;;
  *) fail "最後の行が「merge しない」でない: $last" ;;
esac
last_no=$(grep -c '' "$OUT")
[ "$pass_line" -lt "$last_no" ] || fail "「merge しない」が「落ちていたチェックが通りました」のあとに出ない"

# 「修正ループのあいだに落ちるようになったチェック」に session-start/s1-c2 が理由の 1 行つきで出る
newly=$(awk '
  index($0, "修正ループのあいだに落ちるようになったチェック") { on = 1; next }
  on && /^[[:space:]]*- / { print; next }
  on { exit }
' "$OUT")
echo "$newly" | grep -Eq 'session-start/s1-c2[:：][[:space:]]*[^[:space:]]' \
  || fail "「修正ループのあいだに落ちるようになったチェック」に session-start/s1-c2 が理由つきで出ない"

# jq は `failed script`
got=$(jq -r '.checks["s1-c2"].result | "\(.state) \(.by)"' daihon/state/scenarios/session-start.json 2>&1)
[ "$got" = "failed script" ] || fail "session-start の s1-c2 の記録が「failed script」でない: $got"

echo "通った: 落ちていたチェックが通ったあと merge しない（終了コード ${rc}）、新しい落ちに session-start/s1-c2 が理由つき、記録は failed script"
exit 0
