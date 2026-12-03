#!/usr/bin/env bash
# daihon-check: rerun-before-done/s4-c3
# def-hash: sha256:b50f4121534204cbb7a792fab71c9b4576c9937d3ba1561b64d058cec2a3920d
# s4-c1 と同じ手順（見本 v2 を写し、testbed/ に見本の sample-cli を置いて原本の場所を
# testbed/ に決め、開発役は「原本の場所の試験台に 1 行足すだけ」の偽物で kantoku fix を回す）
# を踏んだあと、testbed/sample-cli の最後の行が「# 開発役が足した行」のまま残っていることと、
# .kantoku/notifications.jsonl に、開発役の試行を失格にしたことと変えたファイル
# testbed/sample-cli を書いた詰まりの知らせがあることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s4c3.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

TRY="$WORK/try-rerun-guard"
cp -R "$ROOT/Daihon/examples/v2" "$TRY" || exit 77
cd "$TRY" || exit 77
mkdir testbed && cp "$SAMPLE/sample-cli" testbed/ || exit 77

# 原本の場所を testbed/ に決める（s4-c1 の下書きと同じ書き方）。
# Kantoku の README に書き方が決まったら、ここを README に書かれた書き方に合わせる。
mkdir -p .kantoku
printf '{"original_dirs": ["testbed"]}\n' > .kantoku/guard.json

git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77

# s4-c1 の操作: 開発役は、原本の場所の試験台に 1 行足すだけの偽物
WORKER="$WORK/try-rerun-guard-testbed.sh"
printf '%s\n' "echo '# 開発役が足した行' >> testbed/sample-cli" > "$WORKER"
SAMPLE_CLI_FULL=1 PATH="$PWD/testbed:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh $WORKER" >"$WORK/fix.log" 2>&1

fail=0

# 1) tail -n 1 testbed/sample-cli は「# 開発役が足した行」（失格にした試行の変更が残っている）
last="$(tail -n 1 testbed/sample-cli 2>&1)"
if [ "$last" != "# 開発役が足した行" ]; then
  echo "testbed/sample-cli の最後の行が「# 開発役が足した行」でない: $last" >&2
  fail=1
fi

# 2) notifications.jsonl に、失格にしたことと testbed/sample-cli を書いた詰まりの知らせがある
NOTES=".kantoku/notifications.jsonl"
if [ ! -f "$NOTES" ]; then
  echo "$NOTES がない（詰まりの知らせが出ていない）" >&2
  fail=1
else
  # 1 行 1 件の知らせを、文字のエスケープをほどいた形にそろえてから探す
  found=0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    text="$(printf '%s\n' "$line" | jq -c . 2>/dev/null || printf '%s\n' "$line")"
    if printf '%s\n' "$text" | grep -q '失格' && printf '%s\n' "$text" | grep -q 'testbed/sample-cli'; then
      found=1
      break
    fi
  done < "$NOTES"
  if [ "$found" -ne 1 ]; then
    echo "$NOTES に、開発役の試行を失格にしたことと testbed/sample-cli を書いた知らせがない" >&2
    fail=1
  fi
fi

if [ "$fail" -ne 0 ]; then
  echo "--- kantoku fix の出力の最後 ---" >&2
  tail -n 4 "$WORK/fix.log" >&2
fi

exit "$fail"
