#!/usr/bin/env bash
# daihon-check: script-diff/s1-c2
# def-hash: sha256:51cb8888b3975bbec6ce395229606fbaa2b8783e5240e48c2f311795fa5a2eb4
# s1-c1 と同じ準備（見本の v2 台本を一時ディレクトリに写して git で base を commit）をしてから、
# scenarios.md の「## 見送り」の前に session-rename を perl で足し、`daihon diff --since HEAD` が
# `+ session-rename [P3] @solo-dev: セッションの名前を後から変える` の 1 行を出すことを確かめる。
# 台本の ~/Gekidan/.tmp/try-diff の代わりに mktemp の一時ディレクトリを使い、後片づけする。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

for cmd in daihon git perl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "skip: $cmd コマンドが見つからない" >&2
    exit 77
  fi
done

SRC="$ROOT/Daihon/examples/v2"
if [ ! -f "$SRC/daihon/scenarios.md" ]; then
  echo "skip: Daihon/examples/v2 がない（サブモジュールが取得されていない）" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-script-diff-s1c2.XXXXXX")" || {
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

fail() { echo "failed: $1" >&2; exit 1; }

# 台本の操作そのまま。
perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md \
  || fail "perl で scenarios.md を書き換えられない"

# 書き換えが効いたか（見本の形が変わって「## 見送り」がない場合を区別する）。
grep -qF -- '- `session-rename` [P3] @solo-dev: セッションの名前を後から変える' daihon/scenarios.md \
  || fail "scenarios.md に session-rename が足されていない（見本に「## 見送り」の見出しがない？）"

OUT="$(daihon diff --since HEAD 2>&1)"
CODE=$?
printf '%s\n' "$OUT"
echo "(daihon diff の終了コード: $CODE)"

EXPECTED='+ session-rename [P3] @solo-dev: セッションの名前を後から変える'

printf '%s\n' "$OUT" | grep -qxF -- "${EXPECTED}" \
  || fail "出力に「${EXPECTED}」の行がない"

# 出るのはその 1 行だけ（足した・変えた・見送ったの行が他に出ない）。
CHANGES="$(printf '%s\n' "$OUT" | grep -cE '^[+~-] ' || true)"
[ "$CHANGES" -eq 1 ] || fail "変更の行が ${CHANGES} 行出ている（期待は 1 行）"

printf '%s\n' "$OUT" | grep -q '変更なし' && fail "足したのに「変更なし」と出ている"

echo "ok: 「${EXPECTED}」の 1 行だけが出た"
exit 0
