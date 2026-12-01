#!/usr/bin/env bash
# daihon-check: validate-script/s2-c3
# def-hash: sha256:2b012c0bfa0cc3a6d5ed3e4847b8dc1de9341697579d44673ef41f76318eeab0
# 見本の台本から最初の `  - reason:` 行を消すと、daihon validate が
# 終了コード 1 で止まり、`cloud-sync` の行に V2-LIST-REASON が出ることを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
EXAMPLE="$ROOT/Daihon/examples/v2"
[ -f "$EXAMPLE/daihon/scenarios.md" ] || { echo "見本の台本がない: Daihon/examples/v2"; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s2-c3.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

cp -R "$EXAMPLE" "$WORK/try-validate" || exit 1
cd "$WORK/try-validate" || exit 1

perl -ni -e 'print unless /^  - reason:/ && !$n++' daihon/scenarios.md || exit 1

# cloud-sync の行番号（消した後のファイルで）
LINE="$(grep -n '^- `cloud-sync`' daihon/scenarios.md | head -n1 | cut -d: -f1)"
[ -n "$LINE" ] || { echo "scenarios.md に cloud-sync の行がない"; exit 1; }

OUT="$(daihon validate 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

if [ "$CODE" -ne 1 ]; then
  echo "失敗: 終了コードが 1 ではない（${CODE}）"
  exit 1
fi

if ! printf '%s\n' "$OUT" | grep -F "daihon/scenarios.md:$LINE:" | grep -F 'V2-LIST-REASON' | grep -qF 'cloud-sync'; then
  echo "失敗: daihon/scenarios.md:${LINE}（cloud-sync の行）に V2-LIST-REASON が出ていない"
  exit 1
fi

echo "通った: 終了コード 1、daihon/scenarios.md:${LINE}（cloud-sync）に V2-LIST-REASON"
exit 0
