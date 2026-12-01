#!/usr/bin/env bash
# daihon-check: progress-status/s1-c3
# def-hash: sha256:45c693462fba200b1883893aa1774d697e36b88dd28894e2212de88034c1a7dc
#
# 操作: リポジトリのルートで `daihon status` を実行する
# 期待: docs/daihon/scenarios.md の稼働中のシナリオがすべて 1 行ずつ出て、
#       見送りの行は「見送り」としてまとまって出る
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"
export PATH

if ! command -v daihon >/dev/null 2>&1; then
  echo "cannot: daihon コマンドが見つからない" >&2
  exit 77
fi

LIST="docs/daihon/scenarios.md"
if [ ! -f "${LIST}" ]; then
  echo "cannot: ${LIST} が見つからない（カレントディレクトリがリポジトリのルートではない）" >&2
  exit 77
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c3.XXXXXX")" || exit 77
trap 'rm -rf "$TMP"' EXIT

fail() { echo "failed: $*" >&2; exit 1; }

# --- scenarios.md から稼働中と見送りの ID を取り出す（行頭の箇条書きだけ。字下げの after:/reason: は除く）
awk '
  /^## /            { sec = $0; next }
  /^- `[^`]+`/      {
    id = $0; sub(/^- `/, "", id); sub(/`.*/, "", id)
    if (sec == "## シナリオ") print id > active
    else if (sec == "## 見送り") print id > deferred
  }
' active="$TMP/active.txt" deferred="$TMP/deferred.txt" "$LIST"
touch "$TMP/active.txt" "$TMP/deferred.txt"

n_active=$(wc -l < "$TMP/active.txt" | tr -d ' ')
n_deferred=$(wc -l < "$TMP/deferred.txt" | tr -d ' ')
[ "${n_active}" -gt 0 ] || fail "${LIST} から稼働中のシナリオを読み取れない"

# --- daihon status を実行する
daihon status > "$TMP/out.txt" 2> "$TMP/err.txt"
rc=$?
if [ "${rc}" -ne 0 ]; then
  cat "$TMP/err.txt" >&2
  fail "daihon status の終了コードが ${rc}"
fi

# --- 出力を「シナリオ」と「見送り」の節に分ける（節の見出しは行頭の単語だけの行）
awk '
  /^[^ ]/ { sec = $0; next }
  sec == "シナリオ" { print > sc }
  sec == "見送り"   { print > df }
' sc="$TMP/out_scen.txt" df="$TMP/out_def.txt" "$TMP/out.txt"
touch "$TMP/out_scen.txt" "$TMP/out_def.txt"

grep -qx 'シナリオ' "$TMP/out.txt" || fail "出力に「シナリオ」の節がない"
if [ "${n_deferred}" -gt 0 ]; then
  grep -qx '見送り' "$TMP/out.txt" || fail "出力に「見送り」の節がない"
fi

# シナリオ節の 1 行目（字下げ 2 つ）から ID を取り出す: "  [P0] id  状態 ..."
grep -E '^  \[P[0-9]\] ' "$TMP/out_scen.txt" \
  | sed -E 's/^  \[P[0-9]\] ([^ ]+).*/\1/' > "$TMP/rows_scen.txt"
# 見送り節の行（字下げ 2 つ）から ID を取り出す: "  id  タイトル — 理由: ..."
grep -E '^  [^ ]' "$TMP/out_def.txt" \
  | sed -E 's/^  ([^ ]+).*/\1/' > "$TMP/rows_def.txt"

errors=0
err() { echo "  - $*" >&2; errors=$((errors + 1)); }

while IFS= read -r id; do
  c=$(grep -cx -- "${id}" "$TMP/rows_scen.txt")
  [ "${c}" -eq 1 ] || err "稼働中の ${id} がシナリオ節に ${c} 行出ている（1 行のはず）"
  grep -qx -- "${id}" "$TMP/rows_def.txt" && err "稼働中の ${id} が見送り節に出ている"
done < "$TMP/active.txt"

while IFS= read -r id; do
  c=$(grep -cx -- "${id}" "$TMP/rows_def.txt")
  [ "${c}" -eq 1 ] || err "見送りの ${id} が見送り節に ${c} 行出ている（1 行のはず）"
  grep -qx -- "${id}" "$TMP/rows_scen.txt" && err "見送りの ${id} がシナリオ節に混ざっている"
done < "$TMP/deferred.txt"

# 一覧にないシナリオが出ていないか
while IFS= read -r id; do
  grep -qx -- "${id}" "$TMP/active.txt" || err "一覧にない ${id} がシナリオ節に出ている"
done < "$TMP/rows_scen.txt"
while IFS= read -r id; do
  grep -qx -- "${id}" "$TMP/deferred.txt" || err "一覧の見送りにない ${id} が見送り節に出ている"
done < "$TMP/rows_def.txt"

# 見送り節がシナリオ節より後ろにまとまって出ているか（見送りの見出しは 1 回だけ）
c_def_head=$(grep -cx '見送り' "$TMP/out.txt")
if [ "${n_deferred}" -gt 0 ] && [ "${c_def_head}" -ne 1 ]; then
  err "「見送り」の見出しが ${c_def_head} 回出ている（まとまっていない）"
fi

if [ "${errors}" -ne 0 ]; then
  fail "${errors} 件のずれ（稼働中 ${n_active}・見送り ${n_deferred}）"
fi

echo "passed: 稼働中 ${n_active} 本が 1 行ずつ、見送り ${n_deferred} 本が「見送り」節にまとまって出た"
exit 0
