#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s1-c2
# def-hash: sha256:03caa2964c3ca3c76b1b9cb82df19560aae96545cd04ca6d1b2ac64b9dbb9802
#
# s1-c1 と同じ修正ループ（kantoku fix、SAMPLE_CLI_FULL=1 つき）を回したあと、担当でない
# session-start の s1-c2 に見張り直しの記録（state=passed, by=script, at=今日）が付いたことを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

EXAMPLE="$ROOT/Daihon/examples/v2"
SAMPLE="$ROOT/Daihon/examples/sample-project"
for t in git daihon kantoku jq; do
  command -v "$t" >/dev/null 2>&1 || { echo "必要な道具がありません: $t"; exit 77; }
done
[ -d "$EXAMPLE" ] || { echo "見本の台本がありません: Daihon/examples/v2"; exit 77; }
[ -x "$SAMPLE/sample-cli" ] || { echo "見本の試験台がありません: Daihon/examples/sample-project/sample-cli"; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/verify-recheck-s1c2.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

fail() { echo "落ちた: $*"; echo "----- kantoku fix の出力 -----"; cat "$WORK/out.txt" 2>/dev/null; exit 1; }

# s1-c1 の手順（前提）。見本の試験台を全部ある状態（SAMPLE_CLI_FULL=1）で使う
PROJ="$WORK/try-recheck"
cp -R "$EXAMPLE" "$PROJ" || exit 77
cd "$PROJ" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77

daihon check done-notify s2-c2 --fail --reason '本文の文字が小さい' >"$WORK/check.txt" 2>&1 \
  || { cat "$WORK/check.txt"; fail "daihon check done-notify s2-c2 --fail が失敗した"; }

SAMPLE_CLI_FULL=1 PATH="$SAMPLE:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker 'cmd:touch fixed.txt' >"$WORK/out.txt" 2>&1
# kantoku fix の終了コードと出力は s1-c1 で確かめるので、ここでは見ない

# s1-c2 の手順
STATE="daihon/state/scenarios/session-start.json"
[ -f "$STATE" ] || fail "$STATE がない"
res="$(jq -c '.checks["s1-c2"].result | {state, by, at}' "$STATE")" || fail "jq が失敗した"
echo "jq の出力: $res"

state="$(printf '%s' "$res" | jq -r '.state')"
by="$(printf '%s' "$res" | jq -r '.by')"
at="$(printf '%s' "$res" | jq -r '.at')"

[ "$state" = "passed" ] || fail "state が passed でない（${state}）"
[ "$by" = "script" ] || fail "by が script でない（${by}）"

# at が今日の日付（UTC で書かれた場合に備えて UTC の今日も認める）
at_day="${at:0:10}"
today_local="$(date +%Y-%m-%d)"
today_utc="$(date -u +%Y-%m-%d)"
[ "$at_day" = "$today_local" ] || [ "$at_day" = "$today_utc" ] \
  || fail "at が今日の日付でない（at=${at}、今日=${today_local}）: session-start が修正ループの中で見張り直されていない"

echo "通った: session-start/s1-c2 は state=passed, by=script, at=${at}（今日）"
exit 0
