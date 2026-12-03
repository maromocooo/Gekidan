#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s4-c3
# def-hash: sha256:09abd685cc95d379d514001a28416804651156759b9b09eea70068dcb8d25644
# シナリオを指定しない kantoku fix --dry-run が順番待ちから session-start を選び、
# タスクに s1-c2 と落ちた理由が書かれ、タスクを作っても順番待ちに session-start が残ることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

SAMPLE_DIR="$ROOT/Daihon/examples/sample-project"
EXAMPLE="$ROOT/Daihon/examples/v2"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
[ -x "$SAMPLE_DIR/sample-cli" ] || { echo "sample-cli が見つからない"; exit 77; }
[ -d "$EXAMPLE" ] || { echo "examples/v2 が見つからない"; exit 77; }

mkdir -p "$ROOT/.tmp"
TMP="$(mktemp -d "$ROOT/.tmp/verify-s4-c3.XXXXXX")" || exit 77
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

# s4-c1・s4-c2 と同じ前準備: session-start/s1-c2 を落ちた記録にして、修正ループを 2 回回す
PATH="$RUN_PATH" kantoku watch --root . --once --scenario session-start --no-model --force \
  > "$TMP/watch.out" 2>&1
for i in 1 2; do
  PATH="$RUN_PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
    --max-retries 1 --worker 'cmd:touch fixed.txt' > "$TMP/fix$i.out" 2>&1
done

# s4-c3: シナリオを指定しない修正ループ（--dry-run）、タスク、順番待ち
KANTOKU_WORKER=none kantoku fix --root . --dry-run > "$TMP/dry.out" 2>&1
drc=$?
echo "--- kantoku fix --dry-run（終了コード ${drc}）"
cat "$TMP/dry.out"

cat .kantoku/tasks/*-session-start.md > "$TMP/task.md" 2>/dev/null
trc=$?
echo "--- cat .kantoku/tasks/*-session-start.md（終了コード ${trc}）"
cat "$TMP/task.md"

kantoku fix --root . --queue > "$TMP/queue.out" 2>&1
qrc=$?
echo "--- kantoku fix --queue（終了コード ${qrc}）"
cat "$TMP/queue.out"

fail=0
ng() { echo "NG: $*"; fail=1; }

# 1. kantoku fix が順番待ちから session-start を選んだと出る
if ! grep '順番待ち' "$TMP/dry.out" | grep -q 'session-start'; then
  ng "kantoku fix が順番待ちから session-start を選んだと出ていない"
fi

# 2. タスクに s1-c2 と落ちた理由が書かれている
if [ "$trc" -ne 0 ] || [ ! -s "$TMP/task.md" ]; then
  ng "session-start のタスクができていない"
else
  grep -q 's1-c2' "$TMP/task.md" || ng "タスクに s1-c2 が書かれていない"
  grep -Eq '理由[^[:space:]]*[[:space:]]*[：:][[:space:]]*[^[:space:]]' "$TMP/task.md" \
    || ng "タスクに落ちた理由が書かれていない"
fi

# 3. 順番待ちには session-start が残っている
if [ "$qrc" -ne 0 ]; then
  ng "kantoku fix --queue が終了コード ${qrc} で終わった（順番待ちが見られない）"
elif ! grep -q 'session-start' "$TMP/queue.out"; then
  ng "順番待ちに session-start が残っていない"
fi

[ "$fail" -eq 0 ] && echo "OK" || exit 1
