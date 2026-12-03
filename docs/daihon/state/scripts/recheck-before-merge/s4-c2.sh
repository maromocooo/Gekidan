#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s4-c2
# def-hash: sha256:a8a624844f24bc15d49f8f27710e3c907913838bf51d3bf39abefc1eeba38430
# 同じ修正ループを 2 回続けても、順番待ちには session-start が 1 件だけ入っていることを確かめる。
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
TMP="$(mktemp -d "$ROOT/.tmp/verify-s4-c2.XXXXXX")" || exit 77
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

# 入った日時の候補（日をまたいでもよいように前後の日付を取る）
d_before="$(date +%Y-%m-%d)"

# s4-c1 と同じ前準備: session-start/s1-c2 を落ちた記録にして、修正ループを 1 回回す
PATH="$RUN_PATH" kantoku watch --root . --once --scenario session-start --no-model --force \
  > "$TMP/watch.out" 2>&1
PATH="$RUN_PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' > "$TMP/fix1.out" 2>&1

# s4-c2: 同じ kantoku fix をもう 1 度実行してから、順番待ちを見る
PATH="$RUN_PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' > "$TMP/fix2.out" 2>&1
PATH="$RUN_PATH" kantoku fix --root . --queue > "$TMP/queue.out" 2>&1
qrc=$?
d_after="$(date +%Y-%m-%d)"
echo "--- kantoku fix --queue（終了コード ${qrc}）"
cat "$TMP/queue.out"

fail=0
ng() { echo "NG: $*"; fail=1; }
Q="$TMP/queue.out"
DESC='作業セッションを作り、一覧で確かめる'

# 1. session-start の説明が出る（1 件だけなので 1 度だけ）
n_desc="$(grep -c "$DESC" "$Q")"
if [ "$n_desc" -eq 0 ]; then
  ng "session-start の説明「${DESC}」が出ていない"
elif [ "$n_desc" -gt 1 ]; then
  ng "session-start の説明が ${n_desc} 回出ている（同じシナリオが 2 度入っている）"
fi
grep -q 'session-start' "$Q" || ng "session-start が出ていない"

# 2. 順番待ちは 1 件だけ（ほかのシナリオが入っていない。件数が出るなら 1 件）
for other in session-handoff done-notify hotkey-resume; do
  grep -q "$other" "$Q" && ng "順番待ちに ${other} が出ている（1 件だけでない）"
done
if grep -Eo '[0-9]+[[:space:]]*件' "$Q" | grep -Evq '^1[[:space:]]*件$'; then
  ng "順番待ちの件数が 1 件でない: $(grep -Eo '[0-9]+[[:space:]]*件' "$Q" | tr '\n' ' ')"
fi

# 3. s1-c2 と落ちた理由の 1 行が出る（同じ行の区切りのあと、または次の行に理由）
if ! awk '
  pending && NF { if ($0 !~ /s[0-9]+-c[0-9]+/) found=1; pending=0 }
  /s1-c2/ {
    line=$0; sub(/.*s1-c2/, "", line)
    if (line ~ /^[^[:alnum:]]*[：:—-][[:space:]]*[^[:space:]]/) found=1; else pending=1
  }
  END { exit found ? 0 : 1 }
' "$Q"; then
  ng "s1-c2 と落ちた理由の 1 行が出ていない"
fi

# 4. 入った日時が出る（今日の日付）
date_re="($d_before|$d_after|${d_before//-//}|${d_after//-//})"
grep -Eq "$date_re" "$Q" || ng "入った日時（${d_before}）が出ていない"

[ "$fail" -eq 0 ] && echo "OK" || exit 1
