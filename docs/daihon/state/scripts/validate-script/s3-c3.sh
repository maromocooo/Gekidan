#!/usr/bin/env bash
# daihon-check: validate-script/s3-c3
# def-hash: sha256:79d1f76f8298b540d58b04cd491199a47ae6573a5cfd39d57951ba0e828e67b4
# 見本の v2 台本のシナリオに状態記号つきのチェック行（`- [x] [auto] ...`）を足すと、
# `daihon validate` が終了コード 1 で、追加した行に V2-CHECK-SYNTAX を出すことを確かめる。
# 終了コード: 0 = 通った、77 = この環境では実行できない、それ以外 = 落ちた。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

EXAMPLE="$ROOT/Daihon/examples/v2"
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon コマンドが見つかりません" >&2
  exit 77
fi
if [ ! -d "$EXAMPLE" ]; then
  echo "見本の台本がありません: $EXAMPLE" >&2
  exit 77
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c3.XXXXXX")" || exit 77
trap 'rm -rf "$TMP"' EXIT

WORK="$TMP/try-validate"
cp -R "$EXAMPLE" "$WORK" || exit 77
cd "$WORK" || exit 77

TARGET="daihon/scenarios/session-start.md"
[ -f "$TARGET" ] || { echo "$TARGET がありません" >&2; exit 1; }
printf '%s\n' '- [x] [auto] s2-c2: sample-cli list を実行する → demo が出る' >> "$TARGET"
LINE="$(wc -l < "$TARGET" | tr -d ' ')"

OUT="$(daihon validate 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

if [ "$CODE" -ne 1 ]; then
  echo "NG: 終了コードが 1 ではありません（${CODE}）" >&2
  exit 1
fi
if ! printf '%s\n' "$OUT" | grep -F "$TARGET:$LINE:" | grep -qF 'V2-CHECK-SYNTAX'; then
  echo "NG: $TARGET:$LINE に V2-CHECK-SYNTAX が出ていません" >&2
  exit 1
fi

echo "OK: 終了コード 1、$TARGET:$LINE に V2-CHECK-SYNTAX"
exit 0
