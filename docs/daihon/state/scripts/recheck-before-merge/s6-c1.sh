#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s6-c1
# def-hash: sha256:7ca6ce2919c4e92d3b12ce7583e30a47d2f575e1374b8686a0283b331efab2e2
# 見本の台本（Daihon/examples/v2）の写しに、再実行用スクリプトの無い自動のチェックを
# 12 個足して修正ループを回し、端末にはモデルが要るチェックの件数だけが出て id が出ない
# こと、最後の行が「merge してよい」の判定であること、続けて --json で回した修正ループの
# needs_model が 12 件以上あることを確かめる。
set -u

ROOT="$PWD"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for c in kantoku git jq; do
  command -v "$c" >/dev/null 2>&1 || { echo "必要な道具がない: $c"; exit 77; }
done
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "見本の台本がない"; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "見本の試験台がない"; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s6c1.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

TXT="$WORK/try/fix.txt"
FIX="$WORK/try/fix.json"
ERR="$WORK/err.txt"
fail() {
  echo "落ちた: $*"
  echo "--- fix.txt ---"; cat "$TXT" 2>/dev/null
  echo "--- fix.json ---"; cat "$FIX" 2>/dev/null
  echo "--- 標準エラー ---"; tail -n 40 "$ERR" 2>/dev/null
  exit 1
}

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try" || exit 77
cd "$WORK/try" || exit 77
printf '\n### Step 3: 数を増やすためのチェック\n' >> daihon/scenarios/session-start.md || exit 77
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  printf -- '- [auto] s3-c%s: sample-cli list を実行する → 終了コード 0 で終わる\n' "$i" >> daihon/scenarios/session-start.md || exit 77
done
git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base || exit 77

# 1 回目: 端末向けの出力
SAMPLE_CLI_FULL=1 PATH="$SAMPLE:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker 'cmd:touch fixed.txt' >"$TXT" 2>"$ERR"
rc1=$?
[ "$rc1" -eq 0 ] || fail "1 回目の kantoku fix の終了コードが 0 でない: $rc1"

# モデルが要るチェックの件数（12 以上）が 1 行で出る
count_line=$(grep 'モデルが要る' "$TXT" | awk '{
  s = $0
  while (match(s, /[0-9]+/)) {
    n = substr(s, RSTART, RLENGTH) + 0
    if (n >= 12) { print $0; exit }
    s = substr(s, RSTART + RLENGTH)
  }
}')
[ -n "$count_line" ] || fail "fix.txt にモデルが要るチェックの件数（12 以上）の行がない"

# tail は「merge してよい」の判定の行
last=$(tail -n 1 "$TXT")
printf '%s\n' "$last" | grep -q 'merge してよい' || fail "最後の行が「merge してよい」の判定でない: $last"

# grep -c は 0（id の一覧は端末に出ない）
n_ids=$(grep -c 'session-start/s3-c' "$TXT")
[ "$n_ids" = "0" ] || fail "fix.txt に session-start/s3-c の id が出ている（grep -c が $n_ids）"

# 2 回目: 同じ修正ループを --json つきで
SAMPLE_CLI_FULL=1 PATH="$SAMPLE:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker 'cmd:touch fixed.txt' --json >"$FIX" 2>>"$ERR"
rc2=$?
[ "$rc2" -eq 0 ] || fail "2 回目の kantoku fix（--json）の終了コードが 0 でない: $rc2"

jq -e . "$FIX" >/dev/null 2>&1 || fail "fix.json が JSON として読めない"
nm=$(jq '.needs_model | length' "$FIX")
[ "$nm" -ge 12 ] 2>/dev/null || fail "jq '.needs_model | length' が 12 以上でない: $nm"

echo "通った: kantoku fix はどちらも終了コード 0、件数の行「$count_line」、最後の行「$last」、grep -c は 0、needs_model は $nm 件"
exit 0
