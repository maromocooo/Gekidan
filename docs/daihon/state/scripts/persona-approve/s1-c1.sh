#!/usr/bin/env bash
# daihon-check: persona-approve/s1-c1
# def-hash: sha256:ee9d8b62efbd9b009457d93aa76606e6c6c39314798201b0d597d5553a45f481
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写して daihon status を走らせ、
# 「ペルソナ」の欄で @solo-dev が「承認済み」、@two-machine-dev が「承認後に変更あり」と出ることを確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。台本の手順の ~/Gekidan/.tmp/try-persona の代わりに mktemp を使う。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

if ! command -v daihon >/dev/null 2>&1; then
  echo "skip: daihon コマンドが見つからない" >&2
  exit 77
fi

SRC="$ROOT/Daihon/examples/v2"
if [ ! -d "$SRC" ]; then
  echo "skip: Daihon/examples/v2 がない（サブモジュールが取得されていない）" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-persona-s1c1.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-persona"
cd "$WORK/try-persona"

OUT="$(daihon status 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

fail() { echo "failed: $1" >&2; exit 1; }

[ "$CODE" -eq 0 ] || fail "daihon status の終了コードが ${CODE}（期待は 0）"

# 「ペルソナ」の見出しから次の空行までを取り出す
SECTION="$(printf '%s\n' "$OUT" | awk '
  /^ペルソナ[[:space:]]*$/ { on = 1; next }
  on && /^[[:space:]]*$/   { exit }
  on                       { print }
')"
[ -n "$SECTION" ] || fail "「ペルソナ」の欄がない"

SOLO="$(printf '%s\n' "$SECTION" | grep -E '^[[:space:]]*@solo-dev[[:space:]]' || true)"
TWO="$(printf '%s\n' "$SECTION" | grep -E '^[[:space:]]*@two-machine-dev[[:space:]]' || true)"

[ -n "$SOLO" ] || fail "ペルソナの欄に @solo-dev の行がない"
[ -n "$TWO" ] || fail "ペルソナの欄に @two-machine-dev の行がない"

printf '%s\n' "$SOLO" | grep -q '— 承認済み' \
  || fail "@solo-dev が「承認済み」になっていない: $SOLO"
printf '%s\n' "$SOLO" | grep -q '承認後に変更あり' \
  && fail "@solo-dev が「承認後に変更あり」になっている: $SOLO"

printf '%s\n' "$TWO" | grep -q '— 承認後に変更あり' \
  || fail "@two-machine-dev が「承認後に変更あり」になっていない: $TWO"

echo "ok: ペルソナの欄で @solo-dev は承認済み、@two-machine-dev は承認後に変更あり"
exit 0
