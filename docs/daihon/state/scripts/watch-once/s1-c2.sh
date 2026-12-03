#!/usr/bin/env bash
# daihon-check: watch-once/s1-c2
# def-hash: sha256:9cb2396118c58e1d5c471c9433ff3baf67a5737e14c690ec7e5f0d07cafff779
# 再実行用スクリプト: kantoku watch --once のあと git status --porcelain に出るのは
# daihon/state/ の下だけで、.kantoku/ は出ない
#
# カレントディレクトリはリポジトリ（Gekidan）のルート。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
EXAMPLE="$ROOT/Daihon/examples/v2"
SAMPLE_BIN="$ROOT/Daihon/examples/sample-project"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "$EXAMPLE/daihon" ] || { echo "見本の台本がない: Daihon/examples/v2" >&2; exit 77; }
[ -x "$SAMPLE_BIN/sample-cli" ] || { echo "sample-cli がない: Daihon/examples/sample-project" >&2; exit 77; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-watch-once-c2.XXXXXX")" || exit 77
trap 'rm -rf "$TMP"' EXIT
WORK="$TMP/try-watch"

# 準備（s1-c1 と同じ）: 見本を一時ディレクトリに写して git で base を作り、見張りを 1 回走らせる
cp -R "$EXAMPLE" "$WORK" || exit 77
(
  cd "$WORK" &&
  git init -q &&
  git add -A &&
  git -c user.name=kantoku-verify -c user.email=verify@example.invalid -c commit.gpgsign=false commit -qm base
) || { echo "一時リポジトリの準備に失敗" >&2; exit 77; }

(
  cd "$WORK" &&
  PATH="$SAMPLE_BIN:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model --json
) >"$TMP/out.json" 2>"$TMP/err.log"
CODE=$?
if [ "$CODE" -ne 0 ]; then
  echo "前提の kantoku watch の終了コードが ${CODE}（期待は 0）" >&2
  tail -n 20 "$TMP/err.log" >&2
  exit 1
fi

# 操作: git status --porcelain
( cd "$WORK" && git status --porcelain ) >"$TMP/status.txt" 2>"$TMP/status-err.log" || {
  echo "git status が失敗" >&2; cat "$TMP/status-err.log" >&2; exit 1;
}

echo "--- git status --porcelain"
cat "$TMP/status.txt"
echo "---"

fail=0
lines=0
state_lines=0
while IFS= read -r line; do
  [ -n "$line" ] || continue
  lines=$((lines + 1))
  paths="${line:3}"
  # 名前の変更（R/C）は "old -> new" の両方を見る
  for p in ${paths// -> / }; do
    p="${p%\"}"; p="${p#\"}"
    case "$p" in
      .kantoku|.kantoku/*)
        echo ".kantoku/ が変わったファイルとして出た: $line" >&2; fail=1 ;;
      daihon/state/*)
        state_lines=$((state_lines + 1)) ;;
      *)
        echo "daihon/state/ の外のファイルが出た: $line" >&2; fail=1 ;;
    esac
  done
done <"$TMP/status.txt"

if [ "$state_lines" -eq 0 ]; then
  echo "daihon/state/ の下の変更が 1 つも出ない（見張りが状態を記録していない）" >&2
  fail=1
fi

[ "$fail" -eq 0 ] || exit 1
echo "git status --porcelain に出たのは daihon/state/ の下の $lines 件だけで、.kantoku/ は出なかった"
exit 0
