#!/usr/bin/env bash
# daihon-check: script-diff/s2-c1
# def-hash: sha256:155f7e44b9e68967b289ba494a960d18038ef2c5eb8522bbe16af8a16cfe39aa
# s1-c1・s1-c2 と同じ準備（見本の v2 台本を一時ディレクトリに写して git で base を commit し、
# session-rename を足す）をしてから、session-start.md の「出力の行に」を「出力の 1 行目に」に変え、
# `daihon diff --since HEAD` が `~ session-start: チェック変更 s1-c2` の 1 行を出すことを確かめる。
# 「続けて」なので HEAD は base のまま。s1-c2 で足した `+ session-rename ...` の行も一緒に出るのは正しい。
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
if [ ! -f "$SRC/daihon/scenarios.md" ] || [ ! -f "$SRC/daihon/scenarios/session-start.md" ]; then
  echo "skip: Daihon/examples/v2 がない（サブモジュールが取得されていない）" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-script-diff-s2c1.XXXXXX")" || {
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

# s1-c2 の操作（前のチェックの続き）。
perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md \
  || fail "perl で scenarios.md を書き換えられない（s1-c2 の準備）"

# 台本の操作そのまま。
grep -qF '出力の行に' daihon/scenarios/session-start.md \
  || fail "見本の session-start.md に「出力の行に」がない（見本の形が変わった？）"
perl -pi -e 's/出力の行に/出力の 1 行目に/' daihon/scenarios/session-start.md \
  || fail "perl で session-start.md を書き換えられない"
grep -qF '出力の 1 行目に' daihon/scenarios/session-start.md \
  || fail "session-start.md が書き換わっていない"

OUT="$(daihon diff --since HEAD 2>&1)"
CODE=$?
printf '%s\n' "$OUT"
echo "(daihon diff の終了コード: $CODE)"

[ "$CODE" -eq 0 ] || fail "daihon diff の終了コードが ${CODE}"

EXPECTED='~ session-start: チェック変更 s1-c2'
PREV='+ session-rename [P3] @solo-dev: セッションの名前を後から変える'

N="$(printf '%s\n' "$OUT" | grep -cxF -- "${EXPECTED}" || true)"
[ "$N" -eq 1 ] || fail "「${EXPECTED}」の行が ${N} 行（期待は 1 行）"

# 手順を変えたシナリオの行（~）は session-start の 1 行だけ。
TILDES="$(printf '%s\n' "$OUT" | grep -cE '^~ ' || true)"
[ "$TILDES" -eq 1 ] || fail "「~」の行が ${TILDES} 行出ている（期待は 1 行）"

# ほかに出てよい変更の行は、s1-c2 で足した session-rename の行だけ（HEAD は base のままなので）。
OTHERS="$(printf '%s\n' "$OUT" | grep -E '^[+~-] ' | grep -vxF -- "${EXPECTED}" | grep -vxF -- "${PREV}" || true)"
[ -z "$OTHERS" ] || fail "予期しない変更の行が出ている: ${OTHERS}"

printf '%s\n' "$OUT" | grep -q '変更なし' && fail "変えたのに「変更なし」と出ている"

echo "ok: 「${EXPECTED}」の 1 行が出た"
exit 0
