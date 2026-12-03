#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s4-c4
# def-hash: sha256:806ab2f5045011a8c27087aebd78834d5f4d81c3ff4aed48e4d0864bda2c499c
# 順番待ちに session-start が入っている状態から、本物の sample-cli に戻して見張り直すと
# s1-c2 が通り、kantoku fix --queue が順番待ちは空だと出すことを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

SAMPLE_DIR="$ROOT/Daihon/examples/sample-project"
EXAMPLE="$ROOT/Daihon/examples/v2"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
[ -x "$SAMPLE_DIR/sample-cli" ] || { echo "sample-cli が見つからない"; exit 77; }
[ -d "$EXAMPLE" ] || { echo "examples/v2 が見つからない"; exit 77; }

mkdir -p "$ROOT/.tmp"
TMP="$(mktemp -d "$ROOT/.tmp/verify-s4-c4.XXXXXX")" || exit 77
trap 'rm -rf "$TMP"' EXIT

# list だけ何も出さない偽物の sample-cli
mkdir -p "$TMP/tools"
cat > "$TMP/tools/sample-cli-no-list" <<EOF
#!/bin/sh
[ "\$1" = list ] && exit 0
exec "$SAMPLE_DIR/sample-cli" "\$@"
EOF
chmod +x "$TMP/tools/sample-cli-no-list"

PROJ="$TMP/proj"
cp -R "$EXAMPLE" "$PROJ" || exit 77
cd "$PROJ" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77
mkdir -p bin && cp "$TMP/tools/sample-cli-no-list" bin/sample-cli

RUN_PATH="$PWD/bin:$SAMPLE_DIR:$PATH"

# s4-c1〜s4-c3 と同じ前準備: session-start/s1-c2 を落ちた記録にして、SAMPLE_CLI_FULL=1 で修正ループを 2 回回し、
# シナリオを指定しない --dry-run でタスクを作る
PATH="$RUN_PATH" kantoku watch --root . --once --scenario session-start --no-model --force \
  > "$TMP/watch0.out" 2>&1
for i in 1 2; do
  SAMPLE_CLI_FULL=1 PATH="$RUN_PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
    --max-retries 1 --worker 'cmd:touch fixed.txt' > "$TMP/fix$i.out" 2>&1
done
KANTOKU_WORKER=none kantoku fix --root . --dry-run > "$TMP/dry.out" 2>&1

# 前準備で順番待ちに session-start が入っていなければ、この確認の前提が崩れている
kantoku fix --root . --queue > "$TMP/queue-before.out" 2>&1
echo "--- 前準備のあとの kantoku fix --queue"
cat "$TMP/queue-before.out"
pre_ng=0
if ! grep -q 'session-start' "$TMP/queue-before.out"; then
  echo "NG: 前準備のあと順番待ちに session-start が入っていない"
  pre_ng=1
fi

# s4-c4: 本物の sample-cli に戻して見張り直し、順番待ちを見る
rm -rf bin && PATH="$SAMPLE_DIR:$PATH" kantoku watch --root . --once --scenario session-start \
  --no-model --force > "$TMP/watch.out" 2>&1
wrc=$?
echo "--- kantoku watch（終了コード ${wrc}）"
cat "$TMP/watch.out"

kantoku fix --root . --queue > "$TMP/queue.out" 2>&1
qrc=$?
echo "--- kantoku fix --queue（終了コード ${qrc}）"
cat "$TMP/queue.out"

fail=$pre_ng
ng() { echo "NG: $*"; fail=1; }

# 1. 見張りで s1-c2 が通る（見張りの記録が passed）
STATE_FILE="daihon/state/scenarios/session-start.json"
st="$(jq -r '.checks["s1-c2"].result.state // empty' "$STATE_FILE" 2>/dev/null)"
echo "--- session-start/s1-c2 の記録: ${st:-なし}"
[ "$st" = "passed" ] || ng "見張りのあと session-start/s1-c2 が通っていない（${st:-記録なし}）"

# 2. kantoku fix --queue は順番待ちが空だと出る
if [ "$qrc" -ne 0 ]; then
  ng "kantoku fix --queue が終了コード ${qrc} で終わった"
elif ! grep -Eq '空|ありません|0 件|0件' "$TMP/queue.out"; then
  ng "kantoku fix --queue が順番待ちは空だと出していない"
elif grep -q 'session-start' "$TMP/queue.out"; then
  ng "順番待ちに session-start が残っている"
fi

[ "$fail" -eq 0 ] && echo "OK" || exit 1
