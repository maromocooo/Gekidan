#!/usr/bin/env bash
# daihon-check: watch-once/s2-c3
# def-hash: sha256:c2f6a0d32ace77caa72efbfa672e8c2f486c621ca48fc6615d4ea93c3f1fbe38
# 再実行用スクリプト: 見張りを 3 回（通る・落ちる・確かめられない）走らせたあと、
# `git diff --stat -- . ':!daihon/state'` が何も出さない（台本の中身もコードも変わっていない）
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
KANTOKU_BIN="$(command -v kantoku)"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-watch-once-s2c3.XXXXXX")" || exit 77
trap 'rm -rf "$TMP"' EXIT
WORK="$TMP/try-watch"
FAKE_BIN="$TMP/fake-bin"

# 準備 1（s1-c1）: 見本を一時ディレクトリに写して git で base を作り、本物の sample-cli で見張る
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
) >"$TMP/s1-out.json" 2>"$TMP/s1-err.log" || {
  echo "前提の見張り（本物の sample-cli）が失敗した" >&2
  tail -n 20 "$TMP/s1-err.log" >&2
  exit 1
}

# 準備 2（s2-c1）: 必ず終了コード 1 を返す偽の sample-cli で見張る（終了コードは問わない）
mkdir -p "$FAKE_BIN" &&
printf '#!/bin/sh\nexit 1\n' >"$FAKE_BIN/sample-cli" &&
chmod +x "$FAKE_BIN/sample-cli" || exit 77
(
  cd "$WORK" &&
  PATH="$FAKE_BIN:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model
) >"$TMP/s2-out.log" 2>"$TMP/s2-err.log"

# 準備 3（s2-c2）: PATH を /usr/bin:/bin に絞って見張る（終了コードは問わない）
(
  cd "$WORK" &&
  env PATH=/usr/bin:/bin "$KANTOKU_BIN" watch --root . --once --scenario session-start --force --no-model --json
) >"$TMP/s3-out.json" 2>"$TMP/s3-err.log"

# 操作: 状態（daihon/state）を除いた差分の要約
( cd "$WORK" && git diff --stat -- . ':!daihon/state' ) >"$TMP/diff.txt" 2>"$TMP/diff-err.log"
CODE=$?
if [ "$CODE" -ne 0 ]; then
  echo "git diff の終了コードが $CODE" >&2
  cat "$TMP/diff-err.log" >&2
  exit 1
fi

if [ -s "$TMP/diff.txt" ]; then
  echo "daihon/state の外に差分が出た:" >&2
  cat "$TMP/diff.txt" >&2
  exit 1
fi

# 参考: 状態の下には差分がある（見張りが実際に記録した）ことを表示だけする
STATE_STAT="$(cd "$WORK" && git diff --stat -- daihon/state | tail -n 1)"
echo "git diff --stat -- . ':!daihon/state' は何も出さなかった（daihon/state の下: ${STATE_STAT:-差分なし}）"
exit 0
