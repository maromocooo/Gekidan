#!/usr/bin/env bash
# daihon-check: v1-read/s1-c1
# def-hash: sha256:2cfc30aa6340bd194629d825aa02c32778d9018bb8503485873202c70d134646
# 操作: cd Kantoku && daihon validate
# 期待: 終了コード 0 で、`V2-` で始まる指摘が 1 つも出ない
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v daihon >/dev/null 2>&1 || { echo "SKIP: daihon コマンドが見つからない" >&2; exit 77; }
[ -d "$ROOT/Kantoku" ] || { echo "SKIP: Kantoku サブモジュールがない" >&2; exit 77; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-v1-read-s1-c1.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

before="$(git -C "$ROOT/Kantoku" status --porcelain 2>/dev/null || true)"

( cd "$ROOT/Kantoku" && daihon validate ) >"$TMP/out.txt" 2>&1
code=$?
cat "$TMP/out.txt"

after="$(git -C "$ROOT/Kantoku" status --porcelain 2>/dev/null || true)"

if [ "$code" -ne 0 ]; then
  echo "FAIL: daihon validate の終了コードが $code" >&2
  exit 1
fi
if grep -Eq '(^|[^A-Za-z0-9_-])V2-' "$TMP/out.txt"; then
  echo "FAIL: V2- で始まる指摘が出た:" >&2
  grep -E '(^|[^A-Za-z0-9_-])V2-' "$TMP/out.txt" >&2
  exit 1
fi
if [ "$before" != "$after" ]; then
  echo "FAIL: daihon validate が Kantoku の作業ツリーを変えた" >&2
  exit 1
fi
echo "PASS: 終了コード 0、V2- の指摘なし"
exit 0
