#!/usr/bin/env bash
# daihon-check: v1-read/s2-c1
# def-hash: sha256:15f374ebc18a4d4cff6cffbe0e44ccc8b2d85d657b909c7e214257312f22106f
# v1 の見本（Daihon/examples）を一時ディレクトリに写し、
# daihon check sample-project-workflow s1-c1 --pass を走らせて、
# 終了コード 0 と、scenarios/02-sample-project-workflow.md の s1-c1 の行が
# `- [x] [auto] s1-c1:` で始まる行に変わったこと（本文への書き戻し）を確かめる。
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
TARGET_REL="scenarios/02-sample-project-workflow.md"
if [ ! -f "$SRC/$TARGET_REL" ]; then
  echo "skip: Daihon/examples/$TARGET_REL がない（サブモジュールが取得されていない）" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-v1read-s2c1.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

fail() { echo "failed: $1" >&2; exit 1; }

cp -R "$SRC" "$WORK/try-v1" || fail "見本を一時ディレクトリに写せない"
cd "$WORK/try-v1"

TARGET="$WORK/try-v1/$TARGET_REL"

# 前提: 写した直後は s1-c1 がまだ付いていない（付いていると変化を確かめられない）
BEFORE="$(grep -E '^- \[[ xX]\] \[auto\] s1-c1:' "$TARGET" || true)"
[ -n "$BEFORE" ] || fail "写した直後の $TARGET_REL に s1-c1 の行が見つからない"
printf '%s\n' "$BEFORE" | grep -qE '^- \[ \] \[auto\] s1-c1:' \
  || fail "写した直後の s1-c1 がすでに付いている: $BEFORE"

OUT="$(daihon check sample-project-workflow s1-c1 --pass 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

[ "$CODE" -eq 0 ] || fail "終了コードが ${CODE}（期待は 0）"

AFTER="$(grep -E '\[auto\] s1-c1:' "$TARGET" || true)"
COUNT="$(printf '%s\n' "$AFTER" | grep -c 's1-c1:' || true)"
[ "$COUNT" -eq 1 ] || fail "実行後の s1-c1 の行が $COUNT 行（期待は 1）"
printf '%s\n' "$AFTER" | grep -qE '^- \[x\] \[auto\] s1-c1:' \
  || fail "実行後の s1-c1 の行が \`- [x] [auto] s1-c1:\` で始まらない: $AFTER"

echo "ok: 終了コード 0、$TARGET_REL の s1-c1 が本文で [x] に書き戻された"
exit 0
