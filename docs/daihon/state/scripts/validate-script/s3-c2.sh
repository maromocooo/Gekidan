#!/usr/bin/env bash
# daihon-check: validate-script/s3-c2
# def-hash: sha256:5c210beb635058f06f9a38817e0ac1be17ae6212793d7c99942dab4ab4f5644a
# 見本の台本に理由のない [manual] チェックを足して daihon validate を走らせ、
# 終了コード 0 のまま、足した行に V2-CHECK-MANUAL-REASON の警告が出ることを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

EXAMPLE="$ROOT/Daihon/examples/v2"
if ! command -v daihon >/dev/null 2>&1; then
  echo "cannot: daihon コマンドが見つかりません" >&2
  exit 77
fi
if [ ! -d "$EXAMPLE" ]; then
  echo "cannot: $EXAMPLE がありません" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c2.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

cp -R "$EXAMPLE" "$WORK/try-validate" || exit 77
cd "$WORK/try-validate" || exit 77

TARGET="daihon/scenarios/session-start.md"
printf '%s\n' '- [manual] s2-c2: 実機で sample-cli list を実行する → 一覧が読みやすい' >> "$TARGET"
LINE="$(wc -l < "$TARGET" | tr -d ' ')"

OUT="$(daihon validate 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

if [ "$CODE" -ne 0 ]; then
  echo "FAIL: 終了コードが 0 ではありません（${CODE}）" >&2
  exit 1
fi
if ! printf '%s\n' "$OUT" | grep -F "$TARGET:$LINE:" | grep -q 'V2-CHECK-MANUAL-REASON'; then
  echo "FAIL: $TARGET:$LINE に V2-CHECK-MANUAL-REASON の警告が出ていません" >&2
  exit 1
fi
if ! printf '%s\n' "$OUT" | grep -F "$TARGET:$LINE:" | grep -q '警告'; then
  echo "FAIL: $TARGET:$LINE の指摘が警告になっていません" >&2
  exit 1
fi

echo "OK: 終了コード 0、$TARGET:$LINE に V2-CHECK-MANUAL-REASON の警告"
exit 0
