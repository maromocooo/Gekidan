#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s5-c1
# def-hash: sha256:07af0a0e14a8618be97fcc652fa78d1ad11b2c33b2674d28272d2bab56c2eeaf
# 修正ループのあいだ（見張りが初めて `sample-cli list` を呼んだとき）に人の確認
# done-notify/s2-c2 に「落ちた」の記録が付いても、merge を止めず、
# 「修正ループのあいだに人が記録したもの」として理由つきで出ることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for cmd in daihon kantoku jq git; do
  command -v "$cmd" > /dev/null 2>&1 || { echo "見つからない: $cmd" >&2; exit 77; }
done
SAMPLE_DIR="$ROOT/Daihon/examples/sample-project"
SRC="$ROOT/Daihon/examples/v2"
[ -x "$SAMPLE_DIR/sample-cli" ] || { echo "見本の sample-cli がない" >&2; exit 77; }
[ -d "$SRC" ] || { echo "見本の台本 Daihon/examples/v2 がない" >&2; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s5c1.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

TOOLS="$WORK/tools"
TRY="$WORK/try"
mkdir -p "$TOOLS"

# 1 回目の `list` のときだけ、人の確認 done-notify/s2-c2 に「落ちた」を記録してから本物に渡す偽物
printf '%s\n' '#!/bin/sh' \
  'if [ "$1" = list ] && [ ! -f "$TRY_ROOT/human-marked" ]; then touch "$TRY_ROOT/human-marked"; (cd "$TRY_ROOT" && daihon check done-notify s2-c2 --fail --reason "本文の文字が小さい" > /dev/null 2>&1); fi' \
  "exec \"$SAMPLE_DIR/sample-cli\" \"\$@\"" > "$TOOLS/sample-cli-human"
chmod +x "$TOOLS/sample-cli-human"

cp -R "$SRC" "$TRY" || exit 1
cd "$TRY" || exit 1
git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base || exit 1
mkdir -p bin && cp "$TOOLS/sample-cli-human" bin/sample-cli

OUT="$WORK/fix.out"
TRY_ROOT="$PWD" SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$SAMPLE_DIR:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker 'cmd:touch fixed.txt' > "$OUT" 2>&1
code=$?
cat "$OUT"

BY="$(jq -r '.checks["s2-c2"].result.by' daihon/state/scenarios/done-notify.json 2>&1)"
echo "jq: $BY"

fail=0
ng() { echo "NG: $*" >&2; fail=1; }

# 見出しの行と、それより深く字下げされた続きの行を、その欄として取り出す
section() {
  awk -v h="$1" '
    function indent(s) { match(s, /^[ \t]*/); return RLENGTH }
    on && NF && indent($0) <= lvl { on = 0 }
    !on && index($0, h) { on = 1; lvl = indent($0); print; next }
    on { print }
  ' "$OUT"
}

[ "$code" -eq 0 ] || ng "kantoku fix の終了コードが 0 でない（${code}）"

last="$(grep -v '^[[:space:]]*$' "$OUT" | tail -n 1)"
printf '%s\n' "$last" | grep -q 'merge してよい' || ng "最後の行に「merge してよい」がない: $last"

newly="$(section '修正ループのあいだに落ちるようになったチェック')"
if [ -z "$newly" ]; then
  ng "「修正ループのあいだに落ちるようになったチェック」が出ていない"
else
  printf '%s\n' "$newly" | grep -q '無し' || ng "「修正ループのあいだに落ちるようになったチェック」が無しではない"
fi

human="$(section '修正ループのあいだに人が記録したもの')"
if [ -z "$human" ]; then
  ng "「修正ループのあいだに人が記録したもの」が出ていない"
else
  printf '%s\n' "$human" | grep -q 'done-notify/s2-c2' \
    || ng "「修正ループのあいだに人が記録したもの」に done-notify/s2-c2 がない"
  printf '%s\n' "$human" | grep -q '本文の文字が小さい' \
    || ng "「修正ループのあいだに人が記録したもの」に理由「本文の文字が小さい」がない"
fi

already="$(section '前から落ちていたチェック')"
if printf '%s\n' "$already" | grep -q 'done-notify/s2-c2'; then
  ng "done-notify/s2-c2 が「前から落ちていたチェック」に出ている"
fi

[ "$BY" = human ] || ng "done-notify/s2-c2 の記録の by が human でない（${BY}）"

exit "$fail"
