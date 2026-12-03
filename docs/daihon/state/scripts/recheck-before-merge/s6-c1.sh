#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s6-c1
# def-hash: sha256:e81738465ec97d0fd5e5fa28342a9ef90f7126e4f3f5fdff8eeaf59cdf61ecd1
# 見本の写しに再実行用スクリプトの無い自動のチェックを 3 個足し、修正ループの端末の出力に
# モデルが要るチェックの id が並ばず件数だけが出ること、--json には id が出ることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が無い"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無い"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が無い"; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "見本 Daihon/examples/v2 が無い"; exit 77; }
[ -x "$ROOT/Daihon/examples/sample-project/sample-cli" ] || { echo "sample-cli が無い"; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-s6-c1.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT
T="$WORK/try"

cp -R "$ROOT/Daihon/examples/v2" "$T" || exit 1
cd "$T" || exit 1
printf '\n### Step 3: 少しだけ足したチェック\n' >> daihon/scenarios/session-start.md
for i in 1 2 3; do
  printf -- '- [auto] s3-c%s: sample-cli list を実行する → 終了コード 0 で終わる\n' "$i" >> daihon/scenarios/session-start.md
done
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 1

fail=0
FIXPATH="$ROOT/Daihon/examples/sample-project:$PATH"

SAMPLE_CLI_FULL=1 PATH="$FIXPATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' > fix.txt 2> fix.err
rc1=$?
if [ "$rc1" -ne 0 ]; then echo "NG: 1 回目の kantoku fix の終了コードが ${rc1}"; fail=1; fi

if grep -Eq 'モデルが要る.*[0-9]+ *件' fix.txt; then
  echo "OK: モデルが要るチェックの件数の行がある"
else
  echo "NG: fix.txt にモデルが要るチェックの件数の行が無い"; fail=1
fi

last="$(tail -n 1 fix.txt)"
if printf '%s' "$last" | grep -q '判定' && printf '%s' "$last" | grep -q 'merge してよい'; then
  echo "OK: 最後の行は「merge してよい」の判定"
else
  echo "NG: 最後の行が「merge してよい」の判定でない: ${last}"; fail=1
fi

n="$(grep -c 'session-start/s3-c' fix.txt)"
if [ "$n" = "0" ]; then
  echo "OK: 足した 3 個の id は端末に出ない"
else
  echo "NG: grep -c 'session-start/s3-c' が ${n}（0 のはず）"; grep 'session-start/s3-c' fix.txt; fail=1
fi

SAMPLE_CLI_FULL=1 PATH="$FIXPATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' --json > fix.json 2> fix2.err
rc2=$?
if [ "$rc2" -ne 0 ]; then echo "NG: 2 回目（--json）の kantoku fix の終了コードが ${rc2}"; fail=1; fi

len="$(jq '.needs_model | length' fix.json 2>/dev/null)"
if [ -n "$len" ] && [ "$len" -ge 3 ] 2>/dev/null; then
  echo "OK: needs_model は ${len} 件"
else
  echo "NG: jq '.needs_model | length' が 3 以上でない: ${len:-（読めない）}"; fail=1
fi

exit "$fail"
