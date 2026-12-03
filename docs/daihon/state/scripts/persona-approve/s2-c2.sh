#!/usr/bin/env bash
# daihon-check: persona-approve/s2-c2
# def-hash: sha256:284db6b4e6b14cc83279661c4eb6c51a28cb52f03d0177a539245a0c6f4fc662
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写し、s2-c1 までの手順
# （two-machine-dev の承認、solo-dev.md への 1 行追記、daihon status）を踏んでから
# daihon approve persona nobody を走らせ、終了コード 1 で「`nobody` というペルソナがない」と出て、
# daihon/state/approvals.json がバイト単位で変わらないことを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-persona-s2c2.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-persona"
cd "$WORK/try-persona"

fail() { echo "failed: $1" >&2; exit 1; }

APPROVALS="daihon/state/approvals.json"

# s2-c1 までの手順（前提）
daihon approve persona two-machine-dev >/dev/null 2>&1 \
  || fail "前提の daihon approve persona two-machine-dev が失敗した"
printf '%s\n' '- 長い説明文は読まない' >> daihon/personas/solo-dev.md
daihon status >/dev/null 2>&1 || fail "前提の daihon status が失敗した"

[ -f "$APPROVALS" ] || fail "前提の時点で $APPROVALS がない"
[ ! -e daihon/personas/nobody.md ] || fail "前提が崩れている: daihon/personas/nobody.md がある"
cp "$APPROVALS" "$WORK/approvals.before.json"

# このチェックの操作
OUT="$(daihon approve persona nobody 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

[ "$CODE" -eq 1 ] || fail "daihon approve persona nobody の終了コードが ${CODE}（期待は 1）"

printf '%s\n' "$OUT" | grep -q 'nobody' \
  || fail "出力に nobody が出ていない: $OUT"
printf '%s\n' "$OUT" | grep -qE 'ありません|ない|見つかりません|存在しません' \
  || fail "出力に「ペルソナがない」旨が出ていない: $OUT"

[ -f "$APPROVALS" ] || fail "$APPROVALS が消えた"
cmp -s "$WORK/approvals.before.json" "$APPROVALS" \
  || fail "$APPROVALS が変わった"
grep -q '"nobody"' "$APPROVALS" && fail "$APPROVALS に nobody が記録された"

echo "ok: daihon approve persona nobody は終了コード 1 で「ペルソナ \`nobody\` がありません」と出し、approvals.json は変わらなかった"
exit 0
