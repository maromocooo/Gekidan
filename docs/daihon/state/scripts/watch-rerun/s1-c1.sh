#!/usr/bin/env bash
# daihon-check: watch-rerun/s1-c1
# def-hash: sha256:ac55964482dcfa74149771e1143c333389f6c81945654cdd2e0aa52b185b26e8
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写して git の基点を作り、
# kantoku watch --once --scenario session-start --force --no-model --json を走らせる。
# s1-c1・s1-c2 がスクリプトの再実行（via=script）で passed、model_calls が 0、
# スクリプトのない s1-c3・s2-c1 が needs_model になることを確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

skip() { echo "skip: $1" >&2; exit 77; }
fail() { echo "failed: $1" >&2; exit 1; }

command -v kantoku >/dev/null 2>&1 || skip "kantoku コマンドが見つからない"
command -v git >/dev/null 2>&1 || skip "git が見つからない"
command -v jq >/dev/null 2>&1 || skip "jq が見つからない"

SRC="$ROOT/Daihon/examples/v2"
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -d "$SRC" ] || skip "Daihon/examples/v2 がない（サブモジュールが取得されていない）"
[ -d "$SAMPLE" ] || skip "Daihon/examples/sample-project がない"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-watch-rerun-s1c1.XXXXXX")" || skip "一時ディレクトリを作れない"
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-rerun"
cd "$WORK/try-rerun" || fail "作業ディレクトリに入れない"

export GIT_AUTHOR_NAME=kantoku-verify GIT_AUTHOR_EMAIL=verify@example.invalid
export GIT_COMMITTER_NAME=kantoku-verify GIT_COMMITTER_EMAIL=verify@example.invalid
{ git init -q && git add -A && git commit -qm base; } || fail "git の基点を作れない"

OUT="$(PATH="$SAMPLE:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model --json 2>"$WORK/stderr")"
CODE=$?
cat "$WORK/stderr" >&2
printf '%s\n' "$OUT"

[ "$CODE" -eq 0 ] || fail "kantoku watch の終了コードが ${CODE}（期待は 0）"
printf '%s' "$OUT" | jq -e . >/dev/null 2>&1 || fail "出力が JSON として読めない"

check() {
  printf '%s' "$OUT" | jq -e "$1" >/dev/null 2>&1 || fail "$2"
}

check '.model_calls == 0' "model_calls が 0 でない"
check '.skipped_run == false' "見張りが飛ばされた（--force なのに skipped_run が true）"
for c in s1-c1 s1-c2; do
  check "[.checks[] | select(.check == \"$c\")] | length == 1" "$c が出力にない"
  check ".checks[] | select(.check == \"$c\") | .result == \"passed\" and .via == \"script\"" \
    "$c がスクリプトの再実行で passed になっていない"
done
for c in s1-c3 s2-c1; do
  check "[.checks[] | select(.check == \"$c\")] | length == 1" "$c が出力にない"
  check ".checks[] | select(.check == \"$c\") | .result == \"needs_model\"" \
    "$c が needs_model になっていない"
done

echo "ok: s1-c1・s1-c2 は再実行で passed、model_calls 0、s1-c3・s2-c1 は needs_model"
exit 0
