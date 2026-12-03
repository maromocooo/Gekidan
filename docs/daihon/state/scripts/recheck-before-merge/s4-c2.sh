#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s4-c2
# def-hash: sha256:05d35f10f9ce17e04694e5d7b0a297d0d083ca64701afa912f75e59c0a7c7947
# s4-c1 と同じ前準備（list だけ何も出さない偽物の sample-cli で session-start/s1-c2 を落とし、
# SAMPLE_CLI_FULL=1 で session-handoff の修正ループを回す）のあと、同じ修正ループをもう 1 度回し、
# 順番待ちに session-start が 1 件だけ、説明・s1-c2 と理由・入った日時つきで出ることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

SAMPLE_DIR="$ROOT/Daihon/examples/sample-project"
EXAMPLE="$ROOT/Daihon/examples/v2"
for c in kantoku git awk grep; do
  command -v "$c" >/dev/null 2>&1 || { echo "必要な道具がない: $c"; exit 77; }
done
[ -x "$SAMPLE_DIR/sample-cli" ] || { echo "見本の試験台（sample-cli）がない"; exit 77; }
[ -d "$EXAMPLE" ] || { echo "見本の台本（examples/v2）がない"; exit 77; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/verify-s4-c2.XXXXXX")" || exit 77
trap 'rm -rf "$TMP"' EXIT

PROJ="$TMP/proj"
cp -R "$EXAMPLE" "$PROJ" || exit 77
cd "$PROJ" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77

# list だけ何も出さない偽物の sample-cli を、修正ループの前から置いておく
mkdir -p bin || exit 77
printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/sample-cli" "$@"\n' "$SAMPLE_DIR" > bin/sample-cli || exit 77
chmod +x bin/sample-cli || exit 77

RUN_PATH="$PWD/bin:$SAMPLE_DIR:$PATH"
d_before="$(date +%Y-%m-%d)"

# s4-c1 と同じ前準備
PATH="$RUN_PATH" kantoku watch --root . --once --scenario session-start --no-model --force \
  > "$TMP/watch.out" 2>&1
SAMPLE_CLI_FULL=1 PATH="$RUN_PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' > "$TMP/fix1.out" 2>&1

# s4-c2: 同じ kantoku fix を（SAMPLE_CLI_FULL=1 のまま）もう 1 度実行してから、順番待ちを見る
SAMPLE_CLI_FULL=1 PATH="$RUN_PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' > "$TMP/fix2.out" 2>&1
PATH="$RUN_PATH" kantoku fix --root . --queue > "$TMP/queue.out" 2>&1
qrc=$?
d_after="$(date +%Y-%m-%d)"

Q="$TMP/queue.out"
echo "--- kantoku fix --queue（終了コード ${qrc}）"
cat "$Q"

fail=0
ng() { echo "NG: $*"; fail=1; }
DESC='作業セッションを作り、一覧で確かめる'

# 1. session-start とその説明が出る（1 件だけなので説明は 1 度だけ）
grep -q 'session-start' "$Q" || ng "session-start が出ていない"
n_desc="$(grep -c "$DESC" "$Q")"
if [ "$n_desc" -eq 0 ]; then
  ng "session-start の説明「${DESC}」が出ていない"
elif [ "$n_desc" -gt 1 ]; then
  ng "session-start の説明が ${n_desc} 回出ている（同じシナリオが 2 度入っている）"
fi

# 2. 順番待ちは 1 件だけ（ほかのシナリオが入っていない。件数が出るなら 1 件）
for other in session-handoff done-notify hotkey-resume; do
  grep -q "$other" "$Q" && ng "順番待ちに ${other} が出ている（1 件だけでない）"
done
if grep -Eo '[0-9]+[[:space:]]*件' "$Q" | grep -Evq '^1[[:space:]]*件$'; then
  ng "順番待ちの件数が 1 件でない: $(grep -Eo '[0-9]+[[:space:]]*件' "$Q" | tr '\n' ' ')"
fi

# 3. s1-c2 と落ちた理由の 1 行が出る（区切りのあとに理由、または次の行に理由）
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

if [ "$fail" -ne 0 ]; then
  echo "--- 1 回目の kantoku fix"; cat "$TMP/fix1.out"
  echo "--- 2 回目の kantoku fix"; cat "$TMP/fix2.out"
  exit 1
fi
echo "通った: 2 回目の修正ループのあとも順番待ちは session-start の 1 件だけで、説明・s1-c2 と理由・入った日時が出た"
exit 0
