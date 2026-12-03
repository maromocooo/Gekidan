#!/usr/bin/env bash
# daihon-check: persona-approve/s2-c1
# def-hash: sha256:e5e75b65fb67842b92d083df9de0f408a78587a067141a0686e1b833bd60d4ec
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写し、s1-c2 の続きとして
# daihon approve persona two-machine-dev のあと、daihon/personas/solo-dev.md に 1 行足して daihon status を走らせ、
# 「ペルソナ」の欄で @solo-dev が「承認後に変更あり」と出ることを確かめる（書き換える前は「承認済み」であることも確かめる）。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-persona-s2c1.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-persona"
cd "$WORK/try-persona"

fail() { echo "failed: $1" >&2; exit 1; }

# 「ペルソナ」の見出しから次の空行までのうち、指定したペルソナの行を取り出す
persona_line() {
  printf '%s\n' "$1" | awk '
    /^ペルソナ[[:space:]]*$/ { on = 1; next }
    on && /^[[:space:]]*$/   { exit }
    on                       { print }
  ' | grep -E "^[[:space:]]*@$2[[:space:]]" || true
}

# s1-c2 までの手順（前提）
daihon approve persona two-machine-dev >/dev/null 2>&1 \
  || fail "前提の daihon approve persona two-machine-dev が失敗した"

BEFORE="$(daihon status 2>&1)" || fail "書き換える前の daihon status が失敗した"
SOLO_BEFORE="$(persona_line "$BEFORE" solo-dev)"
[ -n "$SOLO_BEFORE" ] || fail "書き換える前のペルソナの欄に @solo-dev の行がない"
printf '%s\n' "$SOLO_BEFORE" | grep -q '— 承認済み' \
  || fail "書き換える前に @solo-dev が「承認済み」になっていない（前提が崩れている）: $SOLO_BEFORE"

# このチェックの操作
printf '%s\n' '- 長い説明文は読まない' >> daihon/personas/solo-dev.md

OUT="$(daihon status 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

[ "$CODE" -eq 0 ] || fail "daihon status の終了コードが ${CODE}（期待は 0）"

SOLO="$(persona_line "$OUT" solo-dev)"
[ -n "$SOLO" ] || fail "ペルソナの欄に @solo-dev の行がない"

printf '%s\n' "$SOLO" | grep -q '承認後に変更あり' \
  || fail "@solo-dev が「承認後に変更あり」になっていない: $SOLO"
printf '%s\n' "$SOLO" | grep -q '— 承認済み' \
  && fail "@solo-dev が「承認済み」のままになっている: $SOLO"

echo "ok: solo-dev.md を書き換えたあと、ペルソナの欄で @solo-dev が「承認後に変更あり」と出た"
exit 0
