#!/usr/bin/env bash
# daihon-check: progress-status/s1-c1
# def-hash: sha256:700e9f1bd90a3940c1431f614adca5b7a5404b965fc3273ffc0ea20a827f9779
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写して daihon status を走らせ、
# 稼働中の 5 シナリオがそれぞれ 1 行（見出し行）で、期待どおりの状態つきで出ることを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-status-s1c1.XXXXXX")" || {
  echo "skip: 一時ディレクトリを作れない" >&2
  exit 77
}
trap 'rm -rf "$WORK"' EXIT

cp -R "$SRC" "$WORK/try-status"
cd "$WORK/try-status"

OUT="$(daihon status 2>&1)"
CODE=$?
printf '%s\n' "$OUT"

fail() { echo "failed: $1" >&2; exit 1; }

[ "$CODE" -eq 0 ] || fail "終了コードが ${CODE}（期待は 0）"

# 「シナリオ」の節（次の空行まで）だけを取り出す。見送りの節と混ざらないようにする。
SECTION="$(printf '%s\n' "$OUT" | awk '
  /^シナリオ[[:space:]]*$/ { on = 1; next }
  on && /^[[:space:]]*$/  { exit }
  on                       { print }
')"
[ -n "$SECTION" ] || fail "「シナリオ」の節が見つからない"

# 各シナリオの見出し行: 「  [P0] <id>  <状態>  ...」
check_line() {
  local id="$1" state="$2" n
  n="$(printf '%s\n' "$SECTION" | grep -cE "^[[:space:]]*\[P[0-9]\][[:space:]]+${id}[[:space:]]")"
  [ "$n" -eq 1 ] || fail "${id} の見出し行が ${n} 行（期待は 1 行）"
  printf '%s\n' "$SECTION" \
    | grep -E "^[[:space:]]*\[P[0-9]\][[:space:]]+${id}[[:space:]]" \
    | grep -qE "^[[:space:]]*\[P[0-9]\][[:space:]]+${id}[[:space:]]+${state}([[:space:]]|$)" \
    || fail "${id} の状態が「${state}」になっていない"
}

check_line session-start   '作業中'
check_line session-handoff '止まっている'
check_line done-notify     '人の確認待ち'
check_line hotkey-resume   '未検証'
check_line session-archive '詳細なし'

# 見出し行は稼働中のこの 5 つだけ（見送りのシナリオが混ざっていない）
HEADS="$(printf '%s\n' "$SECTION" | grep -cE '^[[:space:]]*\[P[0-9]\][[:space:]]')"
[ "$HEADS" -eq 5 ] || fail "シナリオの見出し行が ${HEADS} 行（期待は 5 行）"

echo "ok: 5 シナリオがそれぞれ 1 行で、期待どおりの状態で出た"
exit 0
