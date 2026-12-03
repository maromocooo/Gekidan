#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s4-c5
# def-hash: sha256:764177e9e3ccb833186bf72983ba753ca9c51abb06b4e123c82571c49491a9f3
# 順番待ちに session-start が 1 件あるとき、kantoku manual に順番待ちの件数が 1 行で出て
# 人の確認の件数が増えておらず、daihon view のページの進み具合の欄にも順番待ち 1 件と出ることを確かめる。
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
TMP="$(mktemp -d "$ROOT/.tmp/verify-s4-c5.XXXXXX")" || exit 77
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

# 人の確認の件数を比べるため、順番待ちに何も入っていないうちの kantoku manual を取っておく
kantoku manual --root . > "$TMP/manual-before.out" 2>&1

# s4-c1〜s4-c3 と同じ前準備: session-start/s1-c2 を落ちた記録にして、SAMPLE_CLI_FULL=1 で修正ループを 2 回回し、
# シナリオを指定しない --dry-run でタスクを作る
PATH="$RUN_PATH" kantoku watch --root . --once --scenario session-start --no-model --force \
  > "$TMP/watch.out" 2>&1
for i in 1 2; do
  SAMPLE_CLI_FULL=1 PATH="$RUN_PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
    --max-retries 1 --worker 'cmd:touch fixed.txt' > "$TMP/fix$i.out" 2>&1
done
KANTOKU_WORKER=none kantoku fix --root . --dry-run > "$TMP/dry.out" 2>&1

# s4-c5: kantoku manual と daihon view
kantoku manual --root . > "$TMP/manual.out" 2>&1
mrc=$?
echo "--- kantoku manual（終了コード ${mrc}）"
cat "$TMP/manual.out"

daihon view --out queue.html > "$TMP/view.out" 2>&1 && sed -e 's/<[^>]*>/ /g' queue.html > queue.txt
vrc=$?
echo "--- daihon view（終了コード ${vrc}）"
cat "$TMP/view.out"

fail=0
ng() { echo "NG: $*"; fail=1; }
has_one() { grep -Eq '(^|[^0-9])1([^0-9]|$)'; }

# 1. kantoku manual に修正ループの順番待ちが 1 件あることが 1 行で出る
if [ "$mrc" -ne 0 ]; then
  ng "kantoku manual が終了コード ${mrc} で終わった"
elif ! grep '順番待ち' "$TMP/manual.out" | has_one; then
  ng "kantoku manual に修正ループの順番待ちが 1 件あることが 1 行で出ていない"
fi

# 2. 人の確認の件数は増えていない
count_of() { grep -m1 '人の確認' "$1" | grep -Eo '[0-9]+[[:space:]]*件' | head -n1 | grep -Eo '[0-9]+'; }
before="$(count_of "$TMP/manual-before.out")"
after="$(count_of "$TMP/manual.out")"
echo "--- 人の確認の件数: 前 ${before:-?} / 後 ${after:-?}"
if [ -z "$before" ] || [ -z "$after" ]; then
  ng "kantoku manual から人の確認の件数が読み取れない"
elif [ "$after" -gt "$before" ]; then
  ng "人の確認の件数が ${before} から ${after} に増えた"
fi

# 3. queue.txt の進み具合の欄に、修正ループの順番待ちが 1 件と出る
if [ "$vrc" -ne 0 ] || [ ! -s queue.txt ]; then
  ng "daihon view でページを書き出せなかった"
else
  awk '/^[[:space:]]*進み具合[[:space:]]*$/ {on=1; next}
       on && /^[[:space:]]*シナリオ[[:space:]]*$/ {exit}
       on {print}' queue.txt > "$TMP/progress.txt"
  echo "--- 進み具合の欄"
  grep -v '^[[:space:]]*$' "$TMP/progress.txt"
  if [ ! -s "$TMP/progress.txt" ]; then
    ng "queue.txt に進み具合の欄が見つからない"
  elif ! grep '順番待ち' "$TMP/progress.txt" | has_one; then
    ng "queue.txt の進み具合の欄に、修正ループの順番待ちが 1 件と出ていない"
  fi
fi

[ "$fail" -eq 0 ] && echo "OK" || exit 1
