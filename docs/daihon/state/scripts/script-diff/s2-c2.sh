#!/usr/bin/env bash
# daihon-check: script-diff/s2-c2
# def-hash: sha256:80a2ca5c8c831b5fb2fc9ae5d1711966573db98cf4412d308f5604317a8c2faa
# s1-c1・s1-c2・s2-c1 と同じ準備（見本の v2 台本を一時ディレクトリに写して git で base を commit し、
# session-rename を足し、session-start.md の「出力の行に」を「出力の 1 行目に」に変える）をしてから、
# scenarios.md の session-archive を「見送り」に移し、`daihon diff --since HEAD` が
# `- session-archive → 見送り: 片づけるほどセッションを溜める人がいない` の 1 行を出すことを確かめる。
# 「続けて」なので HEAD は base のまま。前のチェックの `~ session-start ...` と `+ session-rename ...` も一緒に出るのは正しい。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-script-diff-s2c2.XXXXXX")" || {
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

# s2-c1 の操作（前のチェックの続き）。
perl -pi -e 's/出力の行に/出力の 1 行目に/' daihon/scenarios/session-start.md \
  || fail "perl で session-start.md を書き換えられない（s2-c1 の準備）"

# 台本の操作そのまま。
grep -qF -- '- `session-archive`' daihon/scenarios.md \
  || fail "見本の scenarios.md に session-archive がない（見本の形が変わった？）"
perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md \
  || fail "perl で scenarios.md を書き換えられない"
N_ARCH="$(grep -cF -- '- `session-archive`' daihon/scenarios.md || true)"
[ "$N_ARCH" -eq 1 ] || fail "書き換え後の scenarios.md に session-archive の行が ${N_ARCH} 行（期待は見送りの 1 行）"
grep -qF -- '  - reason: 片づけるほどセッションを溜める人がいない' daihon/scenarios.md \
  || fail "scenarios.md の見送りに session-archive が移っていない"

OUT="$(daihon diff --since HEAD 2>&1)"
CODE=$?
printf '%s\n' "$OUT"
echo "(daihon diff の終了コード: $CODE)"

[ "$CODE" -eq 0 ] || fail "daihon diff の終了コードが ${CODE}"

EXPECTED='- session-archive → 見送り: 片づけるほどセッションを溜める人がいない'
PREV1='~ session-start: チェック変更 s1-c2'
PREV2='+ session-rename [P3] @solo-dev: セッションの名前を後から変える'

N="$(printf '%s\n' "$OUT" | grep -cxF -- "${EXPECTED}" || true)"
[ "$N" -eq 1 ] || fail "「${EXPECTED}」の行が ${N} 行（期待は 1 行）"

# 見送りに移したシナリオの行（-）は session-archive の 1 行だけ。
MINUS="$(printf '%s\n' "$OUT" | grep -cE '^- ' || true)"
[ "$MINUS" -eq 1 ] || fail "「-」の行が ${MINUS} 行出ている（期待は 1 行）"

# ほかに出てよい変更の行は、前のチェック（s1-c2・s2-c1）の 2 行だけ（HEAD は base のままなので）。
OTHERS="$(printf '%s\n' "$OUT" | grep -E '^[+~-] ' | grep -vxF -- "${EXPECTED}" | grep -vxF -- "${PREV1}" | grep -vxF -- "${PREV2}" || true)"
[ -z "$OTHERS" ] || fail "予期しない変更の行が出ている: ${OTHERS}"

printf '%s\n' "$OUT" | grep -q '変更なし' && fail "変えたのに「変更なし」と出ている"

echo "ok: 「${EXPECTED}」の 1 行が出た"
exit 0
