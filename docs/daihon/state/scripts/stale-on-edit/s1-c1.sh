#!/usr/bin/env bash
# daihon-check: stale-on-edit/s1-c1
# def-hash: sha256:20773f23074f93b8be40f234554e579caa5aa18fdba60b5efbe4d4460f27b899
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写し、done-notify の s1-c2 の期待だけを
# 「1 行増える」→「1 行だけ増える」に書き換えて `daihon status --json` を走らせる。
# done-notify の s1-c2 が stale になり、s1-c3 と s2-c1 は passed のままであることを確かめる。
# 手順の ~/Gekidan/.tmp/try-stale の代わりに mktemp の一時ディレクトリを使い、リポジトリを汚さない。
# カレントディレクトリはリポジトリ（Gekidan）のルート。終了コード 0 = 通った、77 = 実行できない、他 = 落ちた。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

skip() { echo "skip: $1" >&2; exit 77; }
fail() { echo "failed: $1" >&2; exit 1; }

command -v daihon >/dev/null 2>&1 || skip "daihon コマンドが見つからない"
command -v perl   >/dev/null 2>&1 || skip "perl が見つからない"
command -v jq     >/dev/null 2>&1 || skip "jq が見つからない"

SRC="$ROOT/Daihon/examples/v2"
[ -d "$SRC" ] || skip "Daihon/examples/v2 がない（サブモジュールが取得されていない）"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-stale-s1c1.XXXXXX")" || skip "一時ディレクトリを作れない"
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-stale"
cd "$WORK/try-stale" || fail "一時ディレクトリに入れない"

MD="daihon/scenarios/done-notify.md"
[ -f "$MD" ] || fail "$MD がない"

# 書き換えの前提: s1-c2 の行に「1 行増える」がある
grep -q 's1-c2:.*1 行増える' "$MD" || fail "s1-c2 の行に「1 行増える」がない（見本が変わった）"

perl -pi -e 's/1 行増える/1 行だけ増える/ if /s1-c2:/' "$MD" || fail "perl での書き換えに失敗"

grep -q 's1-c2:.*1 行だけ増える' "$MD" || fail "s1-c2 の行が書き換わっていない"
# s2-c1 の行も「1 行増える」を含むが、書き換わっていないこと
grep -q 's2-c1:.*1 行増える' "$MD" || fail "s2-c1 の行まで書き換わった"

JSON="$(daihon status --json)"
CODE=$?
[ "$CODE" -eq 0 ] || { printf '%s\n' "$JSON"; fail "daihon status --json の終了コードが $CODE"; }

st() {
  printf '%s\n' "$JSON" | jq -r --arg c "$1" '
    .scenarios[] | select(.id == "done-notify") | .steps[].checks[] | select(.id == $c) | .status'
}

C12="$(st s1-c2)"; C13="$(st s1-c3)"; C21="$(st s2-c1)"
echo "done-notify: s1-c2=$C12 s1-c3=$C13 s2-c1=$C21"

[ "$C12" = "stale" ]  || fail "s1-c2 が stale ではない（${C12}）"
[ "$C13" = "passed" ] || fail "s1-c3 が passed ではない（${C13}）"
[ "$C21" = "passed" ] || fail "s2-c1 が passed ではない（${C21}）"

STALE="$(printf '%s\n' "$JSON" | jq -c '.scenarios[] | select(.id == "done-notify") | .stale_checks')"
[ "$STALE" = '["s1-c2"]' ] || fail "done-notify の stale_checks が ${STALE}（期待は [\"s1-c2\"]）"

echo "ok: done-notify の s1-c2 が stale、s1-c3 と s2-c1 は passed のまま"
exit 0
