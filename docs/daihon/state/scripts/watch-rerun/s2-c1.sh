#!/usr/bin/env bash
# daihon-check: watch-rerun/s2-c1
# def-hash: sha256:93090ec3072d9c47c718053f949f5c949245d0852e9f61833496b48b7d502789
# 見本の v2 台本を一時ディレクトリに写して git の基点を作り、前提として s1-c1・s1-c2 と同じ
# 見張りを 2 回走らせたあと、session-start の s1-c2 の定義を perl で書き換えて
# kantoku watch --force --no-model をもう一度走らせる。
# s1-c2 が stale_script で再実行されず、s1-c1 は再実行で passed のまま、
# daihon status --json で s1-c2 が stale と分かることを確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

skip() { echo "skip: $1" >&2; exit 77; }
fail() { echo "failed: $1" >&2; exit 1; }

for c in kantoku daihon git jq perl; do
  command -v "$c" >/dev/null 2>&1 || skip "$c コマンドが見つからない"
done

SRC="$ROOT/Daihon/examples/v2"
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -d "$SRC/daihon" ] || skip "Daihon/examples/v2 がない（サブモジュールが取得されていない）"
[ -d "$SAMPLE" ] || skip "Daihon/examples/sample-project がない"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-watch-rerun-s2c1.XXXXXX")" || skip "一時ディレクトリを作れない"
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-rerun" || skip "見本を写せない"
cd "$WORK/try-rerun" || fail "作業ディレクトリに入れない"

export GIT_AUTHOR_NAME=kantoku-verify GIT_AUTHOR_EMAIL=verify@example.invalid
export GIT_COMMITTER_NAME=kantoku-verify GIT_COMMITTER_EMAIL=verify@example.invalid
{ git init -q && git add -A && git -c commit.gpgsign=false commit -qm base; } || skip "git の基点を作れない"

MD="daihon/scenarios/session-start.md"
watch() { PATH="$SAMPLE:$PATH" kantoku watch --root . --once --scenario session-start "$@" --json; }

# 前提（s1-c1）: --force --no-model で見張る
watch --force --no-model >"$WORK/out1.json" 2>"$WORK/err1.log"
CODE=$?
[ "$CODE" -eq 0 ] || { tail -n 20 "$WORK/err1.log" >&2; fail "前提 1 の kantoku watch の終了コードが $CODE"; }
jq -e '[.checks[] | select(.check == "s1-c2" and .result == "passed" and .via == "script")] | length == 1' \
  "$WORK/out1.json" >/dev/null 2>&1 || fail "前提: 書き換え前の s1-c2 がスクリプトで passed になっていない"

# 前提（s1-c2）: --force なしで見張る
watch >"$WORK/out2.json" 2>"$WORK/err2.log" || fail "前提 2 の kantoku watch が失敗した"

daihon status --json >"$WORK/status-before.json" 2>"$WORK/status-before.err" \
  || fail "書き換え前の daihon status --json が失敗した"
H_BEFORE="$(jq '[.scenarios[] | select(.id == "session-start") | .steps[].checks[] | select(.id == "s1-c2") | .history | length][0]' "$WORK/status-before.json")"

# 操作: s1-c2 の定義を書き換えて、もう一度 --force --no-model で見張る
grep -q '出力の行に' "$MD" || fail "$MD に書き換え対象の『出力の行に』がない"
perl -pi -e 's/出力の行に/出力の 1 行目に/' "$MD" || fail "perl での書き換えに失敗した"
grep -q '出力の 1 行目に' "$MD" || fail "書き換えが反映されていない"

watch --force --no-model >"$WORK/out3.json" 2>"$WORK/err3.log"
CODE=$?
cat "$WORK/err3.log" >&2
echo "--- 書き換え後の見張りの出力"
cat "$WORK/out3.json"
echo
echo "---"

[ "$CODE" -eq 0 ] || fail "書き換え後の kantoku watch の終了コードが ${CODE}（期待は 0）"
jq -e . "$WORK/out3.json" >/dev/null 2>&1 || fail "書き換え後の出力が JSON として読めない"
jq -e '.skipped_run == false' "$WORK/out3.json" >/dev/null || fail "--force なのに見張りを飛ばした"
jq -e '(.model_calls // 0) == 0' "$WORK/out3.json" >/dev/null || fail "--no-model なのに model_calls が 0 でない"

C2="$(jq -c '[.checks[] | select(.check == "s1-c2")][0]' "$WORK/out3.json")"
[ "$(jq -r '.result' <<<"$C2")" = "stale_script" ] || fail "s1-c2 が stale_script でない: $C2"
jq -e '.via != "script" and (has("exit_code") | not)' <<<"$C2" >/dev/null \
  || fail "s1-c2 の古いスクリプトが再実行された: $C2"

C1="$(jq -c '[.checks[] | select(.check == "s1-c1")][0]' "$WORK/out3.json")"
jq -e '.result == "passed" and .via == "script" and .exit_code == 0' <<<"$C1" >/dev/null \
  || fail "s1-c1 が再実行で passed になっていない: $C1"

daihon status --json >"$WORK/status.json" 2>"$WORK/status.err" || {
  cat "$WORK/status.err" >&2; fail "daihon status --json が失敗した"; }
ST="$(jq -c '[.scenarios[] | select(.id == "session-start") | .steps[].checks[] | {id, status, h: (.history | length)}]' "$WORK/status.json")"
echo "daihon status: $ST"
jq -e '.[] | select(.id == "s1-c2") | .status == "stale"' <<<"$ST" >/dev/null \
  || fail "daihon status で s1-c2 が stale でない"
jq -e '.[] | select(.id == "s1-c1") | .status == "passed"' <<<"$ST" >/dev/null \
  || fail "daihon status で s1-c1 が passed でない"
H_AFTER="$(jq '.[] | select(.id == "s1-c2") | .h' <<<"$ST")"
[ "$H_BEFORE" = "$H_AFTER" ] || fail "s1-c2 の履歴が増えた（$H_BEFORE → ${H_AFTER}）。古いスクリプトで記録された疑い"

echo "ok: s1-c2 は stale_script で再実行されず（履歴 $H_AFTER 件のまま）、s1-c1 は再実行で passed、daihon status で s1-c2 は stale"
exit 0
