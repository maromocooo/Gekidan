#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s2-c1
# def-hash: sha256:71167af2b1925360e26df8355ad82172923274668af0af1cd3f85dbb38eb437d
# ほかを壊した直し（list だけ何も出さない偽物の sample-cli を置く）なら、
# kantoku fix は担当シナリオが通ったあと「merge しない」と言い切り、終了コードが 0 でない。
set -u

ROOT="$PWD"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for t in kantoku jq git; do
  command -v "$t" >/dev/null 2>&1 || { echo "$t が見つからない" >&2; exit 77; }
done
SAMPLE_DIR="$ROOT/Daihon/examples/sample-project"
EXAMPLE="$ROOT/Daihon/examples/v2"
[ -x "$SAMPLE_DIR/sample-cli" ] || { echo "sample-cli が見つからない" >&2; exit 77; }
[ -d "$EXAMPLE" ] || { echo "examples/v2 が見つからない" >&2; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s2c1.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# 偽物の sample-cli（list だけ何も出さない）と、それを置く開発役
TOOLS="$WORK/tools"
mkdir -p "$TOOLS"
printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/sample-cli" "$@"\n' "$SAMPLE_DIR" > "$TOOLS/sample-cli-no-list"
chmod +x "$TOOLS/sample-cli-no-list"
printf 'mkdir -p bin\ncp "%s/sample-cli-no-list" bin/sample-cli\n' "$TOOLS" > "$TOOLS/break-list.sh"

PROJ="$WORK/proj"
cp -R "$EXAMPLE" "$PROJ" || exit 77
cd "$PROJ" || exit 77
git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base || exit 77

OUT="$WORK/fix.out"
PATH="$PWD/bin:$SAMPLE_DIR:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker "cmd:sh $TOOLS/break-list.sh" > "$OUT" 2>&1
CODE=$?
cat "$OUT"

# 終了コードが 0 でない
[ "$CODE" -ne 0 ] || fail "kantoku fix の終了コードが 0 だった"

# 「落ちていたチェックが通りました」が出る
PASS_LINE="$(grep -n '落ちていたチェックが通りました' "$OUT" | head -n1 | cut -d: -f1)"
[ -n "$PASS_LINE" ] || fail "「落ちていたチェックが通りました」が出ていない"

# 最後に「merge しない」と出る（通りましたのあと）
LAST="$(grep -v '^[[:space:]]*$' "$OUT" | tail -n1)"
case "$LAST" in
  *"merge しない"*) ;;
  *) fail "最後の行に「merge しない」が無い: $LAST" ;;
esac
NOMERGE_LINE="$(grep -n 'merge しない' "$OUT" | tail -n1 | cut -d: -f1)"
[ "$NOMERGE_LINE" -gt "$PASS_LINE" ] || fail "「merge しない」が「通りました」より前にある"

# 「修正ループのあいだに落ちるようになったチェック」に session-start/s1-c2 が理由つきで出る
SECTION="$(awk '
  /修正ループのあいだに落ちるようになったチェック/ { insec=1; next }
  insec && /^[[:space:]]*- / { print; next }
  insec { insec=0 }
' "$OUT")"
[ -n "$SECTION" ] || fail "「修正ループのあいだに落ちるようになったチェック」の一覧が無い"
echo "$SECTION" | grep -Eq -- '- session-start/s1-c2[:：][[:space:]]*[^[:space:]]' \
  || fail "session-start/s1-c2 が落ちた理由つきで出ていない: $SECTION"

# jq は failed script
J="$(jq -r '.checks["s1-c2"].result | "\(.state) \(.by)"' daihon/state/scenarios/session-start.json)" \
  || fail "jq が失敗した"
[ "$J" = "failed script" ] || fail "jq の出力が「failed script」でない: $J"

echo "通った"
exit 0
