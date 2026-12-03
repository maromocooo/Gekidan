#!/usr/bin/env bash
# daihon-check: validate-script/s1-c2
# def-hash: sha256:91fdbafae222a1f114c9963d620b9d38a4888d41e549d6d5b0d302b1bdbdf73b
#
# 操作: リポジトリのルートで `daihon validate` を実行する
# 期待: 終了コード 0 で、docs/daihon が v2 の台本として検証され、エラー 0 件と出る
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"

# daihon を探す（PATH → リポジトリの .tools/bin → ~/.cargo/bin）
DAIHON="$(command -v daihon 2>/dev/null || true)"
if [ -z "$DAIHON" ]; then
  for cand in "$ROOT/.tools/bin/daihon" "$HOME/.cargo/bin/daihon"; do
    if [ -x "$cand" ]; then DAIHON="$cand"; break; fi
  done
fi
if [ -z "$DAIHON" ]; then
  echo "SKIP: daihon コマンドが見つからない" >&2
  exit 77
fi
if [ ! -d "$ROOT/docs/daihon" ]; then
  echo "SKIP: カレントディレクトリに docs/daihon がない（リポジトリのルートではない）" >&2
  exit 77
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c2.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

set +e
"$DAIHON" validate >"$TMP/out" 2>"$TMP/err"
code=$?
set -e

cat "$TMP/out"
cat "$TMP/err" >&2

fail() { echo "FAIL: $*" >&2; exit 1; }

[ "$code" -eq 0 ] || fail "終了コードが 0 ではない（${code}）"

ALL="$TMP/all"
cat "$TMP/out" "$TMP/err" >"$ALL"

grep -q 'v2' "$ALL" || fail "v2 の台本として検証された表示がない"
grep -q 'docs/daihon' "$ALL" || fail "docs/daihon を検証した表示がない"
grep -q 'エラー 0 件' "$ALL" || fail "エラー 0 件 の表示がない"

echo "OK: daihon validate は終了コード 0、docs/daihon を v2 として検証しエラー 0 件"
exit 0
