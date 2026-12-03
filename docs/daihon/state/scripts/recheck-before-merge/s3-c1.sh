#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s3-c1
# def-hash: sha256:87762bba20bdda1cc9012640af9c39251cfdaf4ebf632b16ab9cc674df300459
# 担当のシナリオが通らない直し（resume だけ落ちる偽物の sample-cli を置く）なら、
# kantoku fix は台本全体を見張り直さずに、理由つきで「merge しない」と出し、終了コードが 0 でない。
set -u

ROOT="$PWD"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for t in kantoku git; do
  command -v "$t" >/dev/null 2>&1 || { echo "$t が見つからない" >&2; exit 77; }
done
SAMPLE_DIR="$ROOT/Daihon/examples/sample-project"
EXAMPLE="$ROOT/Daihon/examples/v2"
[ -x "$SAMPLE_DIR/sample-cli" ] || { echo "sample-cli が見つからない" >&2; exit 77; }
[ -d "$EXAMPLE" ] || { echo "examples/v2 が見つからない" >&2; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s3c1.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# 偽物の sample-cli（resume だけ終了コード 1）と、それを置く開発役
TOOLS="$WORK/tools"
mkdir -p "$TOOLS"
printf '#!/bin/sh\n[ "$1" = resume ] && exit 1\nexec "%s/sample-cli" "$@"\n' "$SAMPLE_DIR" > "$TOOLS/sample-cli-no-resume"
chmod +x "$TOOLS/sample-cli-no-resume"
printf 'mkdir -p bin\ncp "%s/sample-cli-no-resume" bin/sample-cli\n' "$TOOLS" > "$TOOLS/break-resume.sh"

PROJ="$WORK/proj"
cp -R "$EXAMPLE" "$PROJ" || exit 77
cd "$PROJ" || exit 77
git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base || exit 77

OUT="$WORK/fix.out"
PATH="$PWD/bin:$SAMPLE_DIR:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker "cmd:sh $TOOLS/break-resume.sh" > "$OUT" 2>&1
CODE=$?
cat "$OUT"

# 終了コードが 0 でない
[ "$CODE" -ne 0 ] || fail "kantoku fix の終了コードが 0 だった"

# 最後に「merge しない」と、理由として担当の session-handoff が通っていないことが出る
LAST="$(grep -v '^[[:space:]]*$' "$OUT" | tail -n1)"
case "$LAST" in
  *"merge しない"*) ;;
  *) fail "最後の行に「merge しない」が無い: $LAST" ;;
esac
echo "$LAST" | grep -Eq 'session-handoff.*通って(い)?ない' \
  || fail "「merge しない」の理由に、担当の session-handoff が通っていないことが出ていない: $LAST"

# 台本全体の見張り直しは走らない
if grep -Eq '台本全体をモデルなしで見張り直(します|しました)' "$OUT"; then
  fail "台本全体の見張り直しが走った"
fi
if grep -q 'session-start/' "$OUT"; then
  fail "担当でない session-start のチェックが見張られた"
fi

# git status は何も出さない（session-start の記録が変わっていない）
ST="$(git status --porcelain -- daihon/state/scenarios/session-start.json)" || fail "git status が失敗した"
[ -z "$ST" ] || fail "session-start の記録が変わった: $ST"

echo "通った"
exit 0
