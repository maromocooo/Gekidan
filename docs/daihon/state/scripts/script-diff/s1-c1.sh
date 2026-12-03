#!/usr/bin/env bash
# daihon-check: script-diff/s1-c1
# def-hash: sha256:c02a4b6a3529959b5e90ba9018ca6bb0a1b3af7d711fdbe3ffe82842c1e31a05
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写して git で base を commit し、
# `daihon diff --since HEAD` が終了コード 0 で「変更なし」と出すことを確かめる。
# 台本の ~/Gekidan/.tmp/try-diff の代わりに mktemp の一時ディレクトリを使い、後片づけする。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

if ! command -v daihon >/dev/null 2>&1; then
  echo "skip: daihon コマンドが見つからない" >&2
  exit 77
fi
if ! command -v git >/dev/null 2>&1; then
  echo "skip: git コマンドが見つからない" >&2
  exit 77
fi

SRC="$ROOT/Daihon/examples/v2"
if [ ! -d "$SRC" ]; then
  echo "skip: Daihon/examples/v2 がない（サブモジュールが取得されていない）" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-script-diff-s1c1.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-diff"
cd "$WORK/try-diff" || exit 77

# 利用者の git 設定に左右されないよう、仮の名義で commit する。
export GIT_AUTHOR_NAME=kantoku-verify GIT_AUTHOR_EMAIL=kantoku-verify@example.invalid
export GIT_COMMITTER_NAME=kantoku-verify GIT_COMMITTER_EMAIL=kantoku-verify@example.invalid
git init -q && git add -A && git -c commit.gpgsign=false commit -qm base || {
  echo "skip: 一時ディレクトリで git commit できない" >&2
  exit 77
}

OUT="$(daihon diff --since HEAD 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

fail() { echo "failed: $1" >&2; exit 1; }

[ "$CODE" -eq 0 ] || fail "終了コードが ${CODE}（期待は 0）"

printf '%s\n' "$OUT" | grep -q '変更なし' \
  || fail "出力に「変更なし」がない"

# 変更なしなら、足した・変えた・見送ったの行（+ / ~ / - で始まる行）は出ない。
CHANGES="$(printf '%s\n' "$OUT" | grep -cE '^[+~-] ' || true)"
[ "$CHANGES" -eq 0 ] || fail "変更の行が $CHANGES 行出ている"

echo "ok: 終了コード 0、「変更なし」と出た"
exit 0
