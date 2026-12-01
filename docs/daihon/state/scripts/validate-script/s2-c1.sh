#!/usr/bin/env bash
# daihon-check: validate-script/s2-c1
# def-hash: sha256:d7bca4cdc59429eede5415265cdd4a1b7040bd25c3bb9cf900a6146bd5716932
# 見本の台本 (Daihon/examples/v2) の session-start 行のペルソナを存在しない @nobody に変えると、
# daihon validate が終了コード 1 で、daihon/scenarios.md のその行番号と V2-LIST-PERSONA を出すことを確かめる。
# カレントディレクトリはリポジトリのルート。0 = 通った、77 = 実行できない、それ以外 = 落ちた。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v daihon >/dev/null 2>&1 || { echo "daihon コマンドがありません" >&2; exit 77; }
command -v perl   >/dev/null 2>&1 || { echo "perl がありません" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がありません" >&2; exit 77; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s2-c1.XXXXXX")" || exit 77
trap 'cd /; rm -rf "$TMP"' EXIT

WORK="$TMP/try-validate"
cp -R "$ROOT/Daihon/examples/v2" "$WORK" || exit 77
cd "$WORK" || exit 77

perl -pi -e 's/ \@solo-dev:/ \@nobody:/ if /session-start/' daihon/scenarios.md || exit 77

# 書き換えた session-start の行番号
LINE="$(grep -n '`session-start`.*@nobody:' daihon/scenarios.md | head -n1 | cut -d: -f1)"
if [ -z "$LINE" ]; then
  echo "NG: 書き換え後の session-start 行が見つかりません（見本の形が変わった？）" >&2
  exit 1
fi

OUT="$(daihon validate 2>&1)"
CODE=$?
printf '%s\n' "$OUT"
echo "exit=$CODE line=$LINE"

if [ "$CODE" -ne 1 ]; then
  echo "NG: 終了コードが 1 ではなく $CODE" >&2
  exit 1
fi
if ! printf '%s\n' "$OUT" | grep -q "^daihon/scenarios\.md:${LINE}:.*V2-LIST-PERSONA"; then
  echo "NG: daihon/scenarios.md:${LINE} の V2-LIST-PERSONA が出ていない" >&2
  exit 1
fi
echo "OK"
exit 0
