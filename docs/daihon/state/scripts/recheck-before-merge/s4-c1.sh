#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s4-c1
# def-hash: sha256:e0d28befe2c5bea46ac32ee155105ce017b7b01444933bea5e2e0b50544226cc
# 前から落ちていたチェックは merge を止めず、修正ループの順番待ちに入ることを確かめる。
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
TMP="$(mktemp -d "$ROOT/.tmp/verify-s4-c1.XXXXXX")" || exit 77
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

# 修正ループの前に session-start/s1-c2 を落ちた記録にする
PATH="$RUN_PATH" kantoku watch --root . --once --scenario session-start --no-model --force \
  > "$TMP/watch.out" 2>&1

PATH="$RUN_PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' > "$TMP/fix.out" 2>&1
rc=$?
cat "$TMP/fix.out"

fail=0
ng() { echo "NG: $*"; fail=1; }

# 1. 終了コード 0
[ "$rc" -eq 0 ] || ng "kantoku fix の終了コードが 0 でない（$rc）"

# 2. 最後に「merge してよい」
last="$(grep -v '^[[:space:]]*$' "$TMP/fix.out" | tail -n 1)"
printf '%s\n' "$last" | grep -q 'merge してよい' || ng "最後の行に「merge してよい」がない: $last"

# 3. 「前から落ちていたチェック」に session-start/s1-c2 が理由の 1 行つきで出る
if ! awk '
  /前から落ちていたチェック/ { sec=1; next }
  sec && !/^[[:space:]]*-/ { sec=0 }
  sec && /session-start\/s1-c2[：:][[:space:]]*[^[:space:]]/ { found=1 }
  END { exit found ? 0 : 1 }
' "$TMP/fix.out"; then
  ng "「前から落ちていたチェック」に session-start/s1-c2 が理由つきで出ていない"
fi

# 4. 修正ループの順番待ちに session-start（s1-c2）を入れたことが出る
if ! awk '
  prev_hit && /s1-c2/ { found=1 }
  { prev_hit=0 }
  /順番待ち/ && /session-start/ { if (/s1-c2/) found=1; else prev_hit=1 }
  END { exit found ? 0 : 1 }
' "$TMP/fix.out"; then
  ng "修正ループの順番待ちに session-start（s1-c2）を入れたことが出ていない"
fi

[ "$fail" -eq 0 ] && echo "OK" || exit 1
