#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s2-c2
# def-hash: sha256:f00c4a844787a90e832a39905b5552196d86630c7e581f47244a69907c65b8af
# ほかを壊した直し（list だけ何も出さない偽物の sample-cli を置く）なら、
# kantoku fix --json は merge が "blocked"、newly_failed が session-start/s1-c2 だけ、
# already_failed が空、needs_model に session-handoff/s1-c1 があり、終了コードが 0 でない。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s2c2.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# s2-c1 と同じ偽物の sample-cli（list だけ何も出さない）と、それを置く開発役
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

PATH="$PWD/bin:$SAMPLE_DIR:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker "cmd:sh $TOOLS/break-list.sh" --json > fix.json
CODE=$?

# 終了コードが 0 でない
[ "$CODE" -ne 0 ] || fail "kantoku fix の終了コードが 0 だった"

J="$(jq '{merge, newly_failed, already_failed, needs_model}' fix.json)" || fail "jq が失敗した"
echo "$J"

# merge が "blocked"
[ "$(echo "$J" | jq -c '.merge')" = '"blocked"' ] || fail "merge が \"blocked\" でない"

# newly_failed が session-start/s1-c2 だけ
[ "$(echo "$J" | jq -c '.newly_failed')" = '["session-start/s1-c2"]' ] \
  || fail "newly_failed が session-start/s1-c2 だけでない"

# already_failed が空
echo "$J" | jq -e '(.already_failed | type) == "array" and (.already_failed | length) == 0' >/dev/null \
  || fail "already_failed が空でない"

# needs_model に session-handoff/s1-c1 がある
echo "$J" | jq -e '(.needs_model | type) == "array" and (.needs_model | index("session-handoff/s1-c1") != null)' >/dev/null \
  || fail "needs_model に session-handoff/s1-c1 が無い"

echo "通った"
exit 0
