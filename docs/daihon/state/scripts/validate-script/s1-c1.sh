#!/usr/bin/env bash
# daihon-check: validate-script/s1-c1
# def-hash: sha256:9c08abe44129cc3cd36c536e5de3f47687aea30cf01d2dd261a264fd76bb642e
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写して daihon validate を走らせ、
# 終了コード 0・エラー 0 件・警告 2 件（V2-LIST-RISK-NOSPIKE と V2-STATE-SCRIPT）を確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-validate-s1c1.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-validate"
cd "$WORK/try-validate"

OUT="$(daihon validate 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

fail() { echo "failed: $1" >&2; exit 1; }

[ "$CODE" -eq 0 ] || fail "終了コードが ${CODE}（期待は 0）"

printf '%s\n' "$OUT" | grep -q 'エラー 0 件、警告 2 件' \
  || fail "集計行に「エラー 0 件、警告 2 件」がない"

ERRS="$(printf '%s\n' "$OUT" | grep -c 'エラー \[' || true)"
[ "$ERRS" -eq 0 ] || fail "エラーの指摘が $ERRS 件ある"

WARNS="$(printf '%s\n' "$OUT" | grep -c '警告 \[' || true)"
[ "$WARNS" -eq 2 ] || fail "警告の指摘が $WARNS 件（期待は 2）"

printf '%s\n' "$OUT" | grep -q '警告 \[V2-LIST-RISK-NOSPIKE\]' \
  || fail "V2-LIST-RISK-NOSPIKE の警告がない"
printf '%s\n' "$OUT" | grep -q '警告 \[V2-STATE-SCRIPT\]' \
  || fail "V2-STATE-SCRIPT の警告がない"

echo "ok: 終了コード 0、エラー 0 件、警告 2 件（V2-LIST-RISK-NOSPIKE, V2-STATE-SCRIPT）"
exit 0
