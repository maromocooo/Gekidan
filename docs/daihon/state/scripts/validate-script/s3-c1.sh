#!/usr/bin/env bash
# daihon-check: validate-script/s3-c1
# def-hash: sha256:581bc0a37cf4c1d5f16bd6e35f3765a1bc6664788e727b6999aa958d6f918e3b
# 見本の台本の session-start.md に「cargo test を実行する → 自動テストが通る」という
# チェックを足すと、daihon validate が終了コード 0 のまま、足した行に
# V2-CHECK-TESTONLY の警告を出すことを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからない"; exit 77; }
EXAMPLE="$ROOT/Daihon/examples/v2"
[ -f "$EXAMPLE/daihon/scenarios/session-start.md" ] || { echo "見本の台本がない: Daihon/examples/v2"; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c1.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

cp -R "$EXAMPLE" "$WORK/try-validate" || exit 1
cd "$WORK/try-validate" || exit 1

FILE="daihon/scenarios/session-start.md"
printf '%s\n' '- [auto] s2-c2: cargo test を実行する → 自動テストが通る' >> "$FILE" || exit 1
# 足した行の行番号（ファイルの最終行）
LINE="$(wc -l < "$FILE" | tr -d ' ')"
[ "$(tail -n1 "$FILE")" = '- [auto] s2-c2: cargo test を実行する → 自動テストが通る' ] || { echo "行の追加に失敗"; exit 1; }

OUT="$(daihon validate 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

if [ "$CODE" -ne 0 ]; then
  echo "失敗: 終了コードが 0 ではない（${CODE}）"
  exit 1
fi

if ! printf '%s\n' "$OUT" | grep -F "$FILE:$LINE:" | grep -F '警告' | grep -qF 'V2-CHECK-TESTONLY'; then
  echo "失敗: ${FILE}:${LINE}（足した行）に V2-CHECK-TESTONLY の警告が出ていない"
  exit 1
fi

echo "通った: 終了コード 0、${FILE}:${LINE}（足した行）に V2-CHECK-TESTONLY の警告"
exit 0
