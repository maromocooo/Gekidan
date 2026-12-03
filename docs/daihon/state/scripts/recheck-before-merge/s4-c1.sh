#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s4-c1
# def-hash: sha256:62b3a8a040cadd41861afbb6bbcf0a759200cc2df5d51e7be6949c895efe8808
# 見本の台本（Daihon/examples/v2）の写しに、list だけ何も出さない偽物の sample-cli を置き、
# 見張りで session-start/s1-c2 を落ちた記録にしてから session-handoff の修正ループを回す。
# 「merge してよい」・前から落ちていたチェック・順番待ちに入れたことを確かめる。
set -u

ROOT="$PWD"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for c in kantoku git awk grep; do
  command -v "$c" >/dev/null 2>&1 || { echo "必要な道具がない: $c"; exit 77; }
done
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "見本の台本がない"; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "見本の試験台がない"; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s4c1.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

OUT="$WORK/out.txt"
fail() { echo "落ちた: $*"; echo "--- 出力 ---"; cat "$WORK/watch.txt" "$OUT" 2>/dev/null; exit 1; }

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try" || exit 77
cd "$WORK/try" || exit 77
git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base || exit 77

# list だけ何も出さない偽物の sample-cli を、修正ループの前から置いておく
mkdir -p bin || exit 77
printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/sample-cli" "$@"\n' "$SAMPLE" > bin/sample-cli || exit 77
chmod +x bin/sample-cli || exit 77

# 見張りで session-start/s1-c2 を落ちた記録にする
PATH="$PWD/bin:$SAMPLE:$PATH" \
  kantoku watch --root . --once --scenario session-start --no-model --force >"$WORK/watch.txt" 2>&1
grep -q 'session-start/s1-c2: 落ちた' "$WORK/watch.txt" \
  || fail "見張りで session-start/s1-c2 が落ちた記録にならない"

SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$SAMPLE:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker 'cmd:touch fixed.txt' >"$OUT" 2>&1
rc=$?

[ "$rc" -eq 0 ] || fail "kantoku fix の終了コードが 0 でない（${rc}）"

# 最後に「merge してよい」
last=$(grep -v '^[[:space:]]*$' "$OUT" | tail -1)
case "$last" in
  *'merge してよい'*) ;;
  *) fail "最後の行が「merge してよい」でない: $last" ;;
esac

# 指定の見出しの下（字下げされた「- 」の行）を取り出す
section() {
  awk -v h="$1" '
    index($0, h) { on = 1; next }
    on && /^[[:space:]]*- / { print; next }
    on { exit }
  ' "$OUT"
}

# 「前から落ちていたチェック」に session-start/s1-c2 が理由の 1 行つきで出る
section '前から落ちていたチェック' | grep -Eq 'session-start/s1-c2[:：][[:space:]]*[^[:space:]]' \
  || fail "「前から落ちていたチェック」に session-start/s1-c2 が理由つきで出ない"

# 修正ループの順番待ちに session-start（s1-c2）を入れたことが出る
grep '順番待ち' "$OUT" | grep 'session-start' | grep 's1-c2' | grep -q '入れ' \
  || fail "修正ループの順番待ちに session-start（s1-c2）を入れたことが出ない"

echo "通った: merge してよい（終了コード 0）。前から落ちていたチェックに session-start/s1-c2 が理由つきで出て、順番待ちに session-start（s1-c2）を入れたと出た"
exit 0
