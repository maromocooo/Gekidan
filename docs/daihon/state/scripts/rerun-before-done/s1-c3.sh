#!/usr/bin/env bash
# daihon-check: rerun-before-done/s1-c3
# def-hash: sha256:61f50c9dd765b99d24137cc0494e94b3f72c06e26a81ecb466688a0bb2c0361d
# 見本 v2 を一時フォルダに写して kantoku fix --dry-run で起票し、タスクに
#  1) 変えてはいけないのは原本の場所（道具のリポジトリにある試験台・見本の原本）と
#     台本の場所（台本・チェックの定義・再実行用スクリプト）だけであること
#  2) 変えた試行は失格になること
#  3) 見本を写した先は開発中のプロダクトなので直してよいこと
#  4) チェックと製品や原本が食い違っていたら自分で直さずに詰まりとして報告すること
# が書かれているかを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s1c3.XXXXXX")" || exit 77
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
cat "$@" >"$WORK/task.md"

# 引数の正規表現を全部含む行が 1 行でもあれば真
line_has() {
  awk -v pats="$*" '
    BEGIN { n = split(pats, p, " ") }
    { ok = 1; for (i = 1; i <= n; i++) if ($0 !~ p[i]) { ok = 0; break }
      if (ok) { found = 1; exit } }
    END { exit(found ? 0 : 1) }' "$WORK/task.md"
}

fail=0
need() {
  local msg="$1"; shift
  if ! line_has "$@"; then echo "$msg" >&2; fail=1; fi
}

# 1) 変えてはいけないのは 2 つの場所だけ
need "「変えてはいけないのは〜だけ」という書き方がない" \
  '(変えてはいけない|変えてはならない|変更してはいけない)' 'だけ'
need "原本の場所（道具のリポジトリにある試験台・見本の原本）が書かれていない" \
  '原本' '道具' '試験台' '見本'
need "台本の場所（台本・チェックの定義・再実行用スクリプト）が書かれていない" \
  '台本' 'チェックの定義' '再実行用スクリプト'

# 2) 変えた試行は失格
need "原本の場所か台本の場所を変えた試行は失格になる、が書かれていない" \
  '失格' '試行' '(変えた|変更した|変更)'

# 3) 見本を写した先は開発中のプロダクトなので直してよい
need "見本を写した先は開発中のプロダクトなので直してよい、が書かれていない" \
  '(写した先|写し先|コピー先)' 'プロダクト' '(直してかまいません|直してよい|直して構いません|直してかまわない|直して構わない|直してください|変えてよい|変えてかまいません)'

# 4) 食い違っていたら自分で直さずに詰まりとして報告
need "チェックと製品や原本が食い違っていたら自分で直さずに詰まりとして報告する、が書かれていない" \
  '食い違' '(製品|プロダクト)' '原本' '(自分で(直さ|合わせ|変え)ず|自分で(直さ|合わせ|変え)ない)' '詰まり' '(報告|知らせ)'

exit "$fail"
