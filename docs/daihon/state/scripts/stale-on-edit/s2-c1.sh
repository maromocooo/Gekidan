#!/usr/bin/env bash
# daihon-check: stale-on-edit/s2-c1
# def-hash: sha256:dcc2093867892a6b757b39a23b2288884aa43c9c6d2c7b7fc5a0d719d2b9a165
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写し、done-notify の
# 「### Step 1: 初めて通知を出す」を「### Step 1: 通知を初めて出す」に変えて（題名だけの整理）、
# `daihon status` を走らせる。done-notify が「人の確認待ち」のままで、検証待ちのチェックが出ないことを確かめる。
# 念のため `daihon status --json` でも、done-notify のどのチェックも stale になっていないことを見る。
# 手順の ~/Gekidan/.tmp/try-stale の代わりに mktemp の一時ディレクトリを使い、リポジトリを汚さない。
# カレントディレクトリはリポジトリ（Gekidan）のルート。終了コード 0 = 通った、77 = 実行できない、他 = 落ちた。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

skip() { echo "skip: $1" >&2; exit 77; }
fail() { echo "failed: $1" >&2; exit 1; }

command -v daihon >/dev/null 2>&1 || skip "daihon コマンドが見つからない"
command -v perl   >/dev/null 2>&1 || skip "perl が見つからない"

SRC="$ROOT/Daihon/examples/v2"
[ -d "$SRC" ] || skip "Daihon/examples/v2 がない（サブモジュールが取得されていない）"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-stale-s2c1.XXXXXX")" || skip "一時ディレクトリを作れない"
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-stale"
cd "$WORK/try-stale" || fail "一時ディレクトリに入れない"

MD="daihon/scenarios/done-notify.md"
[ -f "$MD" ] || fail "$MD がない"

# done-notify の見出し行と、その次の詳細行（チェックの数・検証待ちなど）を取り出す
block() {
  printf '%s\n' "$1" | awk '
    found { print; exit }
    /\[P[0-9]\] done-notify / { print; found = 1 }'
}

# --- 書き換え前: 人の確認待ちで、検証待ちはない ---
BEFORE="$(daihon status)"
CODE=$?
[ "$CODE" -eq 0 ] || { printf '%s\n' "$BEFORE"; fail "書き換え前の daihon status の終了コードが $CODE"; }
B="$(block "$BEFORE")"
echo "書き換え前:"; printf '%s\n' "$B"
[ -n "$B" ] || fail "書き換え前の表示に done-notify の行がない"
printf '%s\n' "$B" | head -n 1 | grep -q 'done-notify  *人の確認待ち' \
  || fail "書き換え前の done-notify が「人の確認待ち」ではない（見本が変わった）"
printf '%s\n' "$B" | grep -q '検証待ち' && fail "書き換え前から done-notify に検証待ちがある（見本が変わった）"

# --- Step 1 の題名だけを変える（チェックの行は触らない） ---
cp "$MD" "$WORK/done-notify.orig.md"
grep -q '^### Step 1: 初めて通知を出す' "$MD" || fail "Step 1 の題名が「初めて通知を出す」ではない（見本が変わった）"
perl -pi -e 's/^### Step 1: 初めて通知を出す/### Step 1: 通知を初めて出す/' "$MD" || fail "perl での書き換えに失敗"
grep -q '^### Step 1: 通知を初めて出す' "$MD" || fail "Step 1 の題名が書き換わっていない"
# 変わったのが題名の 1 行だけであることを確かめる
CHANGED="$(diff "$WORK/done-notify.orig.md" "$MD" | grep -c '^[<>]')"
[ "$CHANGED" -eq 2 ] || fail "題名以外の行も変わっている（差分の行数 ${CHANGED}）"

# --- daihon status（人が読む表示） ---
AFTER="$(daihon status)"
CODE=$?
[ "$CODE" -eq 0 ] || { printf '%s\n' "$AFTER"; fail "書き換え後の daihon status の終了コードが $CODE"; }
A="$(block "$AFTER")"
echo "書き換え後:"; printf '%s\n' "$A"
[ -n "$A" ] || fail "書き換え後の表示に done-notify の行がない"

printf '%s\n' "$A" | head -n 1 | grep -q 'done-notify  *人の確認待ち' \
  || fail "書き換え後の done-notify が「人の確認待ち」ではなくなった"
printf '%s\n' "$A" | grep -q '検証待ち' \
  && fail "題名を変えただけなのに done-notify に検証待ちのチェックが出た"
# 詳細行（チェックの数）が書き換え前と同じであること
[ "$(printf '%s\n' "$A" | sed -n 2p)" = "$(printf '%s\n' "$B" | sed -n 2p)" ] \
  || fail "done-notify の詳細行が書き換え前と変わった"

# --- 念のため JSON でも stale がないことを見る ---
if command -v python3 >/dev/null 2>&1; then
  JSON="$(daihon status --json)" || fail "daihon status --json が失敗"
  RES="$(printf '%s' "$JSON" | python3 -I -c '
import json, sys
d = json.load(sys.stdin)
s = [x for x in d["scenarios"] if x["id"] == "done-notify"]
if not s:
    print("missing"); sys.exit(0)
s = s[0]
stale = [c["id"] for st in s["steps"] for c in st["checks"] if c.get("status") == "stale"]
print(s.get("status", "") + " " + (",".join(stale) if stale else "-"))
')" || fail "JSON を読めない"
  echo "JSON: $RES"
  [ "$RES" = "ready_for_manual -" ] || fail "JSON での done-notify が「ready_for_manual・stale なし」ではない（${RES}）"
fi

echo "ok: Step 1 の題名を変えても done-notify は「人の確認待ち」のままで、検証待ちのチェックは出なかった"
exit 0
