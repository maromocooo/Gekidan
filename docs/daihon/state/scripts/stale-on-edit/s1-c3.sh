#!/usr/bin/env bash
# daihon-check: stale-on-edit/s1-c3
# def-hash: sha256:4bbf30478d75bfb9bacb5fd989ab14894aaf1270be110d9ca5111e2a2af0637e
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写し、書き換え前の `daihon validate` に
# done-notify/s1-c2.sh の警告がないことを見てから、s1-c1 と同じく s1-c2 の期待だけを書き換え、
# s1-c1・s1-c2 と同じく `daihon status --json` と `daihon status` を走らせたあと、続けて `daihon validate` を走らせる。
# 終了コードが 0 のままで、daihon/state/scripts/done-notify/s1-c2.sh が古いという V2-STATE-SCRIPT の警告が出ることを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-stale-s1c3.XXXXXX")" || skip "一時ディレクトリを作れない"
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-stale"
cd "$WORK/try-stale" || fail "一時ディレクトリに入れない"

MD="daihon/scenarios/done-notify.md"
SCRIPT="daihon/state/scripts/done-notify/s1-c2.sh"
[ -f "$MD" ] || fail "$MD がない"
[ -f "$SCRIPT" ] || fail "$SCRIPT がない（見本が変わった）"

# done-notify/s1-c2.sh についての V2-STATE-SCRIPT 警告の行を取り出す
warn_line() {
  printf '%s\n' "$1" | grep -F "$SCRIPT" | grep -F '[V2-STATE-SCRIPT]'
}

# --- 書き換え前: done-notify/s1-c2.sh の警告はない ---
BEFORE="$(daihon validate 2>&1)"
CODE=$?
[ "${CODE}" -eq 0 ] || { printf '%s\n' "$BEFORE"; fail "書き換え前の daihon validate の終了コードが ${CODE}"; }
warn_line "$BEFORE" >/dev/null && { printf '%s\n' "$BEFORE"; fail "書き換え前から $SCRIPT の V2-STATE-SCRIPT 警告が出ている（見本が変わった）"; }

# --- s1-c2 の期待だけを書き換える（s1-c1 の操作と同じ） ---
grep -q 's1-c2:.*1 行増える' "$MD" || fail "s1-c2 の行に「1 行増える」がない（見本が変わった）"
perl -pi -e 's/1 行増える/1 行だけ増える/ if /s1-c2:/' "$MD" || fail "perl での書き換えに失敗"
grep -q 's1-c2:.*1 行だけ増える' "$MD" || fail "s1-c2 の行が書き換わっていない"

# --- s1-c1・s1-c2 の操作（daihon status --json、daihon status）を順に踏む ---
daihon status --json >/dev/null 2>&1 || fail "daihon status --json が失敗した"
daihon status        >/dev/null 2>&1 || fail "daihon status が失敗した"

# --- 続けて daihon validate ---
AFTER="$(daihon validate 2>&1)"
CODE=$?
echo "書き換え後の daihon validate（終了コード ${CODE}）:"
printf '%s\n' "$AFTER"
[ "${CODE}" -eq 0 ] || fail "書き換え後の daihon validate の終了コードが ${CODE}（0 のままのはず）"

W="$(warn_line "$AFTER")"
[ -n "$W" ] || fail "$SCRIPT についての V2-STATE-SCRIPT 警告が出ない"
printf '%s\n' "$W" | grep -q '警告' || fail "$SCRIPT の V2-STATE-SCRIPT がエラー扱いになっている（警告のはず）"
printf '%s\n' "$W" | grep -q 'done-notify/s1-c2' || fail "警告の中身が done-notify/s1-c2 を指していない"
printf '%s\n' "$AFTER" | grep -q 'エラー 0 件' || fail "まとめ行に「エラー 0 件」がない"

echo "ok: 終了コード 0 のまま、$SCRIPT が古いという V2-STATE-SCRIPT の警告が出た"
exit 0
