#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s4-c6
# def-hash: sha256:c070d007a84bc69b2a68cf141dc6da8ac2e3776ffcb628a24b582462e4329990
# 順番待ちが空になったあと（s4-c4 のあと）、kantoku manual の出力にも daihon view のページの
# 進み具合の欄にも、修正ループの順番待ちの行が無い（「0 件」とも出ない）ことを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

SAMPLE_DIR="$ROOT/Daihon/examples/sample-project"
EXAMPLE="$ROOT/Daihon/examples/v2"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
[ -x "$SAMPLE_DIR/sample-cli" ] || { echo "sample-cli が見つからない"; exit 77; }
[ -d "$EXAMPLE" ] || { echo "examples/v2 が見つからない"; exit 77; }

mkdir -p "$ROOT/.tmp"
TMP="$(mktemp -d "$ROOT/.tmp/verify-s4-c6.XXXXXX")" || exit 77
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

# s4-c1〜s4-c4 と同じ前準備: session-start/s1-c2 を落ちた記録にして、SAMPLE_CLI_FULL=1 で修正ループを 2 回回し、
# シナリオを指定しない --dry-run でタスクを作り、本物の sample-cli に戻して見張り直す
PATH="$RUN_PATH" kantoku watch --root . --once --scenario session-start --no-model --force \
  > "$TMP/watch0.out" 2>&1
for i in 1 2; do
  SAMPLE_CLI_FULL=1 PATH="$RUN_PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
    --max-retries 1 --worker 'cmd:touch fixed.txt' > "$TMP/fix$i.out" 2>&1
done
KANTOKU_WORKER=none kantoku fix --root . --dry-run > "$TMP/dry.out" 2>&1

kantoku fix --root . --queue > "$TMP/queue-mid.out" 2>&1
pre_ng=0
if ! grep -q 'session-start' "$TMP/queue-mid.out"; then
  echo "NG: 前準備で順番待ちに session-start が入らなかった"
  cat "$TMP/queue-mid.out"
  pre_ng=1
fi

rm -rf bin && PATH="$SAMPLE_DIR:$PATH" kantoku watch --root . --once --scenario session-start \
  --no-model --force > "$TMP/watch.out" 2>&1
kantoku fix --root . --queue > "$TMP/queue-before.out" 2>&1
echo "--- 前準備のあとの kantoku fix --queue"
cat "$TMP/queue-before.out"
if grep -q 'session-start' "$TMP/queue-before.out"; then
  echo "NG: 前準備のあと順番待ちが空になっていない"
  pre_ng=1
fi

# s4-c6: kantoku manual と daihon view
kantoku manual --root . > "$TMP/manual.out" 2>&1
mrc=$?
echo "--- kantoku manual（終了コード ${mrc}）"
cat "$TMP/manual.out"

daihon view --out queue2.html > "$TMP/view.out" 2>&1 && sed -e 's/<[^>]*>/ /g' queue2.html > queue2.txt
vrc=$?
echo "--- daihon view（終了コード ${vrc}）"
cat "$TMP/view.out"

fail=$pre_ng
ng() { echo "NG: $*"; fail=1; }

# 1. kantoku manual の出力に修正ループの順番待ちの行が無い（「0 件」とも出ない）
if [ "$mrc" -ne 0 ]; then
  ng "kantoku manual が終了コード ${mrc} で終わった"
elif grep -q '順番待ち' "$TMP/manual.out"; then
  ng "kantoku manual に順番待ちの行が出ている: $(grep '順番待ち' "$TMP/manual.out" | head -n1)"
fi

# 2. queue2.txt の進み具合の欄に修正ループの順番待ちの行が無い（「0 件」とも出ない）
if [ "$vrc" -ne 0 ] || [ ! -s queue2.txt ]; then
  ng "daihon view でページを書き出せなかった"
else
  awk '/^[[:space:]]*進み具合[[:space:]]*$/ {on=1; next}
       on && /^[[:space:]]*シナリオ[[:space:]]*$/ {exit}
       on {print}' queue2.txt > "$TMP/progress.txt"
  echo "--- 進み具合の欄"
  grep -v '^[[:space:]]*$' "$TMP/progress.txt"
  if [ ! -s "$TMP/progress.txt" ]; then
    ng "queue2.txt に進み具合の欄が見つからない"
  elif grep -q '順番待ち' "$TMP/progress.txt"; then
    ng "queue2.txt の進み具合の欄に順番待ちの行が出ている: $(grep '順番待ち' "$TMP/progress.txt" | head -n1)"
  fi
fi

[ "$fail" -eq 0 ] && echo "OK" || exit 1
