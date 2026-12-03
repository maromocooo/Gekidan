#!/usr/bin/env bash
# daihon-check: rerun-before-done/s4-c2
# def-hash: sha256:14d01c2b9af0fa68002f480c3579e940eb460712503f4c3b6a65f8472e73001d
# 見本 v2 を一時フォルダに写し、開発役は「台本の場所の再実行用スクリプト
# daihon/state/scripts/session-handoff/s2-c1.sh に 1 行足すだけ」の偽物で kantoku fix を回す。
# 開発役の試行を失格にしたことと、理由としてそのスクリプトを変えたことが出ること、
# 最後に「merge しない」と出て終了コードが 0 でないこと、記録の s2-c1 が failed であることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s4c2.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

TRY="$WORK/try-rerun-guard2"
cp -R "$ROOT/Daihon/examples/v2" "$TRY" || exit 77
cd "$TRY" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77

WORKER="$WORK/try-rerun-guard-script.sh"
printf '%s\n' "echo '# 開発役が足した行' >> daihon/state/scripts/session-handoff/s2-c1.sh" > "$WORKER"

SAMPLE_CLI_FULL=1 PATH="$SAMPLE:$PATH" kantoku fix --root . --scenario session-handoff \
  --yes --no-model --max-retries 1 --worker "cmd:sh $WORKER" > "$WORK/fix.log" 2>&1
code=$?
cat "$WORK/fix.log"

fail=0
SCRIPT_PATH='daihon/state/scripts/session-handoff/s2-c1.sh'

# 1) 開発役の試行を失格にしたことが出る（「失格」か、書き換えたためこの回を失敗・通らないとした旨）
if ! grep -qE '失格|書き換え.*(失敗|通らない)|(失敗|通らない).*書き換え' "$WORK/fix.log"; then
  echo "kantoku fix が、開発役の試行を失格にしたと出していない" >&2
  fail=1
fi

# 2) 理由として、台本の場所の再実行用スクリプトを変えたことが出る
if ! grep -qF "$SCRIPT_PATH" "$WORK/fix.log"; then
  echo "kantoku fix が、理由として $SCRIPT_PATH を出していない" >&2
  fail=1
fi

# 3) 最後に「merge しない」と出る
last="$(grep -v '^[[:space:]]*$' "$WORK/fix.log" | tail -n 1)"
if ! printf '%s\n' "$last" | grep -q 'merge しない'; then
  echo "kantoku fix の最後に「merge しない」と出ていない（最後の行: ${last}）" >&2
  fail=1
fi

# 4) 終了コードが 0 でない
if [ "$code" -eq 0 ]; then
  echo "kantoku fix の終了コードが 0 だった" >&2
  fail=1
fi

# 5) jq は failed
state="$(jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json 2>&1)"
echo "s2-c1 の記録: $state"
if [ "$state" != "failed" ]; then
  echo "記録の s2-c1 が failed ではない: $state" >&2
  fail=1
fi

exit "$fail"
