#!/usr/bin/env bash
# daihon-check: watch-rerun/s1-c2
# def-hash: sha256:bdb13300be5c404f61477be2816d444f2715e74bf1f7ef552ff013309f14b611
# 見本の v2 台本を一時ディレクトリに写して git の基点を作り、s1-c1 と同じ
# kantoku watch --force --no-model を 1 回走らせたあと、続けて --force なしで走らせる。
# 2 回目はコードが変わっていないので skipped_run: true になり、
# daihon/state/scenarios/session-start.json が 1 回目のあとから変わらないことを確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

skip() { echo "skip: $1" >&2; exit 77; }
fail() { echo "failed: $1" >&2; exit 1; }

command -v kantoku >/dev/null 2>&1 || skip "kantoku コマンドが見つからない"
command -v git >/dev/null 2>&1 || skip "git が見つからない"
command -v jq >/dev/null 2>&1 || skip "jq が見つからない"
command -v cmp >/dev/null 2>&1 || skip "cmp が見つからない"

SRC="$ROOT/Daihon/examples/v2"
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -d "$SRC/daihon" ] || skip "Daihon/examples/v2 がない（サブモジュールが取得されていない）"
[ -d "$SAMPLE" ] || skip "Daihon/examples/sample-project がない"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-watch-rerun-s1c2.XXXXXX")" || skip "一時ディレクトリを作れない"
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-rerun" || skip "見本を写せない"
cd "$WORK/try-rerun" || fail "作業ディレクトリに入れない"

export GIT_AUTHOR_NAME=kantoku-verify GIT_AUTHOR_EMAIL=verify@example.invalid
export GIT_COMMITTER_NAME=kantoku-verify GIT_COMMITTER_EMAIL=verify@example.invalid
{ git init -q && git add -A && git -c commit.gpgsign=false commit -qm base; } || skip "git の基点を作れない"

STATE="daihon/state/scenarios/session-start.json"

# 前提（s1-c1）: --force --no-model で 1 回見張る
PATH="$SAMPLE:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model --json \
  >"$WORK/out1.json" 2>"$WORK/err1.log"
CODE=$?
[ "$CODE" -eq 0 ] || { tail -n 20 "$WORK/err1.log" >&2; fail "前提の kantoku watch の終了コードが ${CODE}（期待は 0）"; }
jq -e '.skipped_run == false' "$WORK/out1.json" >/dev/null 2>&1 || fail "前提の見張り（--force）が走っていない"
[ -f "$STATE" ] || fail "$STATE がない"
cp "$STATE" "$WORK/state-before.json"

# 操作: 続けて --force なしで見張る
PATH="$SAMPLE:$PATH" kantoku watch --root . --once --scenario session-start --json \
  >"$WORK/out2.json" 2>"$WORK/err2.log"
CODE=$?
cat "$WORK/err2.log" >&2
echo "--- 2 回目の出力"
cat "$WORK/out2.json"
echo "---"

[ "$CODE" -eq 0 ] || fail "2 回目の kantoku watch の終了コードが ${CODE}（期待は 0）"
jq -e . "$WORK/out2.json" >/dev/null 2>&1 || fail "2 回目の出力が JSON として読めない"
jq -e '.skipped_run == true' "$WORK/out2.json" >/dev/null 2>&1 || fail "skipped_run が true でない（見張りを飛ばしていない）"
jq -e '(.model_calls // 0) == 0' "$WORK/out2.json" >/dev/null 2>&1 || fail "飛ばしたのに model_calls が 0 でない"
jq -e '(.checks // []) | length == 0' "$WORK/out2.json" >/dev/null 2>&1 || fail "飛ばしたのにチェックを確かめている"

[ -f "$STATE" ] || fail "2 回目のあと $STATE が消えた"
cmp -s "$WORK/state-before.json" "$STATE" || {
  diff "$WORK/state-before.json" "$STATE" >&2 || true
  fail "2 回目の見張りで $STATE が変わった"
}

echo "ok: 2 回目は skipped_run: true（outcome=$(jq -r '.outcome // "-"' "$WORK/out2.json")）で、$STATE は変わらなかった"
exit 0
