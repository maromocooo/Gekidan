#!/usr/bin/env bash
# daihon-check: v1-read/s2-c2
# def-hash: sha256:ebac219a0961015844ec8bd86d6b3a08a48c852ac1c1e94cb393e3f1e7ccab0e
# v1 の見本（Daihon/examples）を一時ディレクトリに写し、s2-c1 と同じく
# daihon check sample-project-workflow s1-c1 --pass を走らせたあと、
# 続けて `test -e daihon/state; echo $?` が `1` を出す（state/ が作られていない）ことを確かめる。
# 念のため、実行の前後でファイル一覧を比べ、state という名前のものが新しく増えていないことも確かめる。
# 台本どおりの ~/Gekidan/.tmp/try-v1 の代わりに mktemp の一時ディレクトリを使う。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
set -uo pipefail

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

if ! command -v daihon >/dev/null 2>&1; then
  echo "skip: daihon コマンドが見つからない" >&2
  exit 77
fi

SRC="$ROOT/Daihon/examples"
if [ ! -f "$SRC/scenarios/02-sample-project-workflow.md" ]; then
  echo "skip: Daihon/examples/scenarios/02-sample-project-workflow.md がない（サブモジュールが取得されていない）" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-v1read-s2c2.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'cd /; rm -rf "$WORK"' EXIT

fail() { echo "failed: $1" >&2; exit 1; }

cp -R "$SRC" "$WORK/try-v1" || fail "見本を一時ディレクトリに写せない"
cd "$WORK/try-v1" || fail "一時ディレクトリに入れない"

# 前提: 写した直後に daihon/state はない
[ ! -e daihon/state ] || fail "写した直後から daihon/state がある（前提が崩れている）"
find . | LC_ALL=C sort > "$WORK/before.txt"

# s2-c1 の操作（前段）
OUT="$(daihon check sample-project-workflow s1-c1 --pass 2>&1)"
CODE=$?
printf '%s\n' "$OUT"
[ "$CODE" -eq 0 ] || fail "前段の daihon check の終了コードが ${CODE}（期待は 0）"

# s2-c2 の操作: 続けて test -e daihon/state; echo $?
RESULT="$(test -e daihon/state; echo $?)"
echo "test -e daihon/state; echo \$? -> $RESULT"
[ "$RESULT" = "1" ] || fail "\`test -e daihon/state; echo \$?\` が '$RESULT'（期待は 1）"

# 補足: state という名前のファイルやディレクトリが新しく作られていない
find . | LC_ALL=C sort > "$WORK/after.txt"
NEW_STATE="$(LC_ALL=C comm -13 "$WORK/before.txt" "$WORK/after.txt" | grep -E '(^|/)state(/|$)' || true)"
[ -z "$NEW_STATE" ] || fail "state が新しく作られている: $NEW_STATE"

echo "ok: daihon check のあとも daihon/state はなく（1）、state/ は作られていない"
exit 0
