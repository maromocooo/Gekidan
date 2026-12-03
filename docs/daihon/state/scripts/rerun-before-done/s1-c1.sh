#!/usr/bin/env bash
# daihon-check: rerun-before-done/s1-c1
# def-hash: sha256:de3afbd8d5cf304e94c0faad36bfeb4c15680c764e865babe7aa7b1c2b810c1a
# 見本 v2 を一時フォルダに写して kantoku fix --dry-run で起票し、
# タスクに「終わったと言う前に再実行用スクリプトを走らせる」節と打ち方があり、
# 最後の行が今までどおりかを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s1c1.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

TRY="$WORK/try-rerun"
cp -R "$ROOT/Daihon/examples/v2" "$TRY" || exit 77
cd "$TRY" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77

if ! KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run >"$WORK/fix.log" 2>&1; then
  echo "kantoku fix --dry-run が失敗した" >&2
  tail -n 5 "$WORK/fix.log" >&2
  exit 1
fi

set -- .kantoku/tasks/*-session-handoff.md
[ -f "$1" ] || { echo "タスクのファイルがない" >&2; exit 1; }
TASK="$(cat "$@")"
fail=0

CMD='kantoku watch --once --scenario session-handoff --no-model --no-record'

# 1) 打ち方が書かれている
if ! printf '%s\n' "$TASK" | grep -qF -- "$CMD"; then
  echo "打ち方 \`$CMD\` がタスクにない" >&2
  fail=1
else
  # 2) 打ち方を含む節（見出しから次の見出しまで）が、終わったと言う前に再実行用スクリプトを走らせるよう書いている
  SECTION="$(printf '%s\n' "$TASK" | awk -v cmd="$CMD" '
    /^#/ { if (found) exit; buf = $0 "\n"; next }
    { buf = buf $0 "\n"; if (index($0, cmd)) found = 1 }
    END { if (found) printf "%s", buf }')"
  if ! printf '%s\n' "$SECTION" | grep -q '再実行'; then
    echo "打ち方のある節に「再実行」の説明がない" >&2
    fail=1
  fi
  if ! printf '%s\n' "$SECTION" | grep -qE '終わ|終え|完了'; then
    echo "打ち方のある節に「終わったと言う前に」の旨がない" >&2
    fail=1
  fi
fi

# 3) 最後の行は今までどおり
LAST="$(printf '%s\n' "$TASK" | awk 'NF { l = $0 } END { print l }')"
EXPECT='チェックを付けるのは Kantoku の見張り役だけ。作業エージェントは台本ディレクトリに書き込まない。'
case "$LAST" in
  "${EXPECT}"|"（${EXPECT}）"|"(${EXPECT})") ;;
  *) echo "最後の行が違う: $LAST" >&2; fail=1 ;;
esac

exit "$fail"
