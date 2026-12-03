#!/usr/bin/env bash
# daihon-check: rerun-before-done/s3-c1
# def-hash: sha256:155ce59af3688a4215dee28d98d48508352180f2771381d7786899c356d38d49
# 見本 v2 を一時フォルダに写して s1-c1 〜 s2-c2 の手順を踏んだ状態を作り、開発役を
# 「再実行の口（kantoku watch --once --no-model --no-record）を走らせて結果を worker-rerun.log に
# 残すだけ」の偽物にして kantoku fix を回す。「落ちていたチェックが通りました」まで進むこと、
# worker-rerun.log に s2-c1 が通ったと出ていること、記録の s2-c1 の by が script であること、
# 台本（state/ を除く）に git の差分がないことを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
command -v shasum >/dev/null 2>&1 || { echo "shasum が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s3c1.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

# 前のチェック（s1-c1 〜 s2-c2）までの状態を作る
TRY="$WORK/try-rerun"
cp -R "$ROOT/Daihon/examples/v2" "$TRY" || exit 77
cd "$TRY" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77
if ! KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run >"$WORK/prep.log" 2>&1; then
  echo "前の手順の kantoku fix --dry-run が失敗した" >&2
  tail -n 5 "$WORK/prep.log" >&2
  exit 1
fi
# s2-c1 の手順（結果は問わない。記録を変えない口なので状態だけ揃える）
(cd daihon && find . -type f -exec shasum {} + | sort) > rerun-before.txt
SAMPLE_CLI_FULL=1 PATH="$SAMPLE:$PATH" \
  kantoku watch --once --scenario session-handoff --no-model --no-record >>"$WORK/prep.log" 2>&1
(cd daihon && find . -type f -exec shasum {} + | sort) > rerun-after.txt
# s2-c2 の手順
mkdir -p bin && printf '#!/bin/sh\n[ "$1" = status ] && exit 0\nexec "%s/sample-cli" "$@"\n' "$SAMPLE" > bin/sample-cli \
  && chmod +x bin/sample-cli
SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$SAMPLE:$PATH" \
  kantoku watch --once --scenario session-handoff --no-model --no-record >>"$WORK/prep.log" 2>&1
rm -rf bin

# 操作: 開発役は、再実行の口を走らせて結果をファイルに残すだけの偽物
WORKER="$WORK/try-rerun-worker.sh"
printf 'kantoku watch --once --scenario session-handoff --no-model --no-record > worker-rerun.log 2>&1\n' > "$WORKER"
SAMPLE_CLI_FULL=1 PATH="$SAMPLE:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh $WORKER" >"$WORK/fix.log" 2>&1

fail=0

# 1) kantoku fix は「落ちていたチェックが通りました」まで進む
if ! grep -q '落ちていたチェックが通りました' "$WORK/fix.log"; then
  echo "kantoku fix が「落ちていたチェックが通りました」まで進んでいない" >&2
  echo "--- kantoku fix の出力の最後 ---" >&2
  tail -n 8 "$WORK/fix.log" >&2
  fail=1
fi

# 2) worker-rerun.log に s2-c1 が通ったと出ている
if [ ! -f worker-rerun.log ]; then
  echo "worker-rerun.log がない（開発役の実行が止められた）" >&2
  fail=1
elif ! grep -E '(^|[^a-z0-9-])s2-c1([^0-9]|$)' worker-rerun.log | grep -qE '通った|通過|passed|PASS'; then
  echo "worker-rerun.log に s2-c1 が通ったと出ていない" >&2
  tail -n 8 worker-rerun.log >&2
  fail=1
fi

# 3) jq は script
by="$(jq -r '.checks["s2-c1"].result.by' daihon/state/scenarios/session-handoff.json 2>&1)"
if [ "$by" != "script" ]; then
  echo "s2-c1 の記録の by が script でない: $by" >&2
  fail=1
fi

# 4) git diff は何も出さない
d="$(git diff --stat HEAD -- daihon ':!daihon/state' 2>&1)"
if [ -n "$d" ]; then
  echo "台本（state/ を除く）に差分がある:" >&2
  printf '%s\n' "$d" | head -n 10 >&2
  fail=1
fi

exit "$fail"
