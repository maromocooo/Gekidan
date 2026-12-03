#!/usr/bin/env bash
# daihon-check: stale-on-edit/s1-c2
# def-hash: sha256:7557b8296b6edf42aba69bea84c7daa7c5f06e3aaf62fb81b928793c98ea8695
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写し、まず書き換え前の `daihon status` で
# done-notify が「人の確認待ち」であることを見てから、s1-c1 と同じく s1-c2 の期待だけを書き換えて
# 続けて `daihon status`（人が読む表示）を走らせる。done-notify が「作業中」に変わり、
# その行の下に「検証待ち（定義が変わった）: s1-c2」が出ることを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-stale-s1c2.XXXXXX")" || skip "一時ディレクトリを作れない"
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

# --- 書き換え前: 人の確認待ち ---
BEFORE="$(daihon status)"
CODE=$?
[ "$CODE" -eq 0 ] || { printf '%s\n' "$BEFORE"; fail "書き換え前の daihon status の終了コードが $CODE"; }
B="$(block "$BEFORE")"
echo "書き換え前:"; printf '%s\n' "$B"
[ -n "$B" ] || fail "書き換え前の表示に done-notify の行がない"
printf '%s\n' "$B" | head -n 1 | grep -q 'done-notify  *人の確認待ち' \
  || fail "書き換え前の done-notify が「人の確認待ち」ではない（見本が変わった）"
printf '%s\n' "$B" | grep -q '検証待ち' && fail "書き換え前から done-notify に検証待ちがある（見本が変わった）"

# --- s1-c2 の期待だけを書き換える（s1-c1 の操作と同じ） ---
grep -q 's1-c2:.*1 行増える' "$MD" || fail "s1-c2 の行に「1 行増える」がない（見本が変わった）"
perl -pi -e 's/1 行増える/1 行だけ増える/ if /s1-c2:/' "$MD" || fail "perl での書き換えに失敗"
grep -q 's1-c2:.*1 行だけ増える' "$MD" || fail "s1-c2 の行が書き換わっていない"

# --- 続けて daihon status ---
AFTER="$(daihon status)"
CODE=$?
[ "$CODE" -eq 0 ] || { printf '%s\n' "$AFTER"; fail "書き換え後の daihon status の終了コードが $CODE"; }
A="$(block "$AFTER")"
echo "書き換え後:"; printf '%s\n' "$A"
[ -n "$A" ] || fail "書き換え後の表示に done-notify の行がない"

printf '%s\n' "$A" | head -n 1 | grep -q 'done-notify  *作業中' \
  || fail "書き換え後の done-notify が「作業中」ではない"
printf '%s\n' "$A" | head -n 1 | grep -q '人の確認待ち' \
  && fail "書き換え後も done-notify が「人の確認待ち」のまま"

DETAIL="$(printf '%s\n' "$A" | sed -n 2p)"
STALE="$(printf '%s\n' "$DETAIL" | grep -o '検証待ち（定義が変わった）: [^ ／]*' | sed 's/^検証待ち（定義が変わった）: //')"
[ -n "$STALE" ] || fail "done-notify の詳細行に「検証待ち（定義が変わった）」がない"
[ "$STALE" = "s1-c2" ] || fail "done-notify の検証待ちのチェックが「${STALE}」（期待は s1-c2 だけ）"

echo "ok: done-notify が「人の確認待ち」から「作業中」に変わり、検証待ちのチェックとして s1-c2 が出た"
exit 0
