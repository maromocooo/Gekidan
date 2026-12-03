#!/usr/bin/env bash
# daihon-check: progress-status/s1-c2
# def-hash: sha256:98f0985072eae2c9bce52791cf031482608566afc5029bcaba614bfa923fc24d
# 見本の v2 台本（Daihon/examples/v2）を一時ディレクトリに写して daihon status を走らせ、
# hotkey-resume の見出し行に「依存待ち: spike:global-hotkey」が出ることと、
# cloud-sync と session-share-link が稼働中のシナリオとは別の「見送り」の節にまとまって出ることを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-status-s1c2.XXXXXX")" || {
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

# 見出しの行から次の空行までを 1 つの節として取り出す
section() {
  printf '%s\n' "$OUT" | awk -v head="$1" '
    $0 ~ "^" head "[[:space:]]*$" { on = 1; next }
    on && /^[[:space:]]*$/         { exit }
    on                             { print }
  '
}

SCEN="$(section 'シナリオ')"
SKIP="$(section '見送り')"
[ -n "$SCEN" ] || fail "「シナリオ」の節が見つからない"
[ -n "$SKIP" ] || fail "「見送り」の節が見つからない"

# hotkey-resume の見出し行に、spike:global-hotkey を待っていると出る
HOTKEY="$(printf '%s\n' "$SCEN" | grep -E '^[[:space:]]*\[P[0-9]\][[:space:]]+hotkey-resume[[:space:]]')"
[ -n "$HOTKEY" ] || fail "hotkey-resume の見出し行がない"
printf '%s\n' "$HOTKEY" | grep -qE '依存待ち:[^—]*spike:global-hotkey' \
  || fail "hotkey-resume の行に「依存待ち: spike:global-hotkey」が出ていない"

# 見送りの 2 つは「見送り」の節に 1 行ずつ出る
for id in cloud-sync session-share-link; do
  n="$(printf '%s\n' "$SKIP" | grep -cE "^[[:space:]]*${id}[[:space:]]")"
  [ "$n" -eq 1 ] || fail "「見送り」の節の ${id} が ${n} 行（期待は 1 行）"
  # 稼働中のシナリオの節には混ざらない
  if printf '%s\n' "$SCEN" | grep -qE "(^|[[:space:]])${id}([[:space:]]|$)"; then
    fail "${id} が「シナリオ」（稼働中）の節に混ざっている"
  fi
done

# 「見送り」の節は「シナリオ」の節より後ろにある（別の節としてまとまっている）
SCEN_AT="$(printf '%s\n' "$OUT" | grep -nE '^シナリオ[[:space:]]*$' | head -1 | cut -d: -f1)"
SKIP_AT="$(printf '%s\n' "$OUT" | grep -nE '^見送り[[:space:]]*$' | head -1 | cut -d: -f1)"
[ "$SKIP_AT" -gt "$SCEN_AT" ] || fail "「見送り」の節が「シナリオ」の節と別にまとまっていない"

echo "ok: hotkey-resume は spike:global-hotkey 待ち、cloud-sync と session-share-link は「見送り」の節にまとまって出た"
exit 0
