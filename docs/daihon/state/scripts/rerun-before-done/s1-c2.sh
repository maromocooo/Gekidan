#!/usr/bin/env bash
# daihon-check: rerun-before-done/s1-c2
# def-hash: sha256:7c0998efa1b20a46f5417fb20043355f7cdbd72428c1da14813f28ac0de38baf
# 見本 v2 を一時フォルダに写して kantoku fix --dry-run で起票し、タスクに
# 再実行用スクリプトで確かめられるチェック（s1-c2, s2-c1）と、確かめられないチェック
# （s1-c1: 定義が変わってスクリプトが古い / s2-c2: 人の確認）が理由つきで分かれて並び、
# 確かめられないものは手順を読んで確かめるよう書かれているかを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s1c2.XXXXXX")" || exit 77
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

# タスクの各行を「確かめられる」組（V）か「確かめられない」組（U）に振り分け、
# 組の中でチェックの id が出てくる行（と、字下げした続きの行）を集める。
#  - 見出し（# で始まる行）は組を切り替える（見出しに言葉がなければ組なし）。
#  - id を含まない行に組の言葉があれば、それ以降の組を切り替える（「確かめられないチェック:」など）。
#  - id を含む行に組の言葉があれば、その行の id はその組（「- 確かめられない: s1-c1（…）」など）。
#  - 台本の本文（「- [auto] s1-c1: …」の行）は数えない。
awk '
function grp(s,   u, v) {
  u = (s ~ /確かめられない|確かめられません|確認できない|走らせられない|走らせない|走らせていない|実行できない/)
  v = (s ~ /確かめられる|確かめられます|確認できる|走らせられる|スクリプトで確かめる/)
  if (u && !v) return "U"
  if (v && !u) return "V"
  return ""
}
function hasid(s, id) {
  return (" " s " ") ~ ("[^a-z0-9-]" id "[^0-9]")
}
BEGIN { n = split("s1-c1 s1-c2 s2-c1 s2-c2", ids, " "); cur = ""; last = "" }
{
  line = $0
  # 前の行の id に続く、字下げした行は理由の続きとして足す
  if (last != "" && line ~ /^[ \t]+[^ \t]/ && !(line ~ /^[ \t]*- \[(auto|manual)/)) {
    split(last, ks, SUBSEP)
    for (k in ks) if (ks[k] != "") text[ks[k]] = text[ks[k]] " " line
  } else {
    last = ""
  }
  if (line ~ /^#/) { cur = grp(line); next }
  if (line ~ /^[ \t]*- \[(auto|manual)/) { last = ""; next }
  found = 0
  for (i = 1; i <= n; i++) if (hasid(line, ids[i])) found = 1
  g = grp(line)
  if (!found) { if (g != "") cur = g; next }
  use = (g != "") ? g : cur
  if (use == "") next
  last = ""
  for (i = 1; i <= n; i++) {
    if (hasid(line, ids[i])) {
      key = use ":" ids[i]
      seen[key] = 1
      text[key] = text[key] " " line
      last = last key SUBSEP
    }
  }
}
END {
  for (i = 1; i <= n; i++) {
    for (gi = 1; gi <= 2; gi++) {
      G = (gi == 1) ? "V" : "U"
      key = G ":" ids[i]
      if (seen[key]) { t = text[key]; gsub(/\t/, " ", t); print key "\t" t }
    }
  }
}' "$WORK/task.md" >"$WORK/groups.tsv"

fail=0
in_group() { grep -q "^$1:$2	" "$WORK/groups.tsv"; }
reason_of() { grep "^$1:$2	" "$WORK/groups.tsv" | cut -f2-; }

# 1) 確かめられるチェックとして s1-c2 と s2-c1
for id in s1-c2 s2-c1; do
  if ! in_group V "$id"; then
    echo "$id が「再実行用スクリプトで確かめられる」チェックとして並んでいない" >&2; fail=1
  fi
  if in_group U "$id"; then
    echo "$id が「確かめられない」側にも並んでいる" >&2; fail=1
  fi
done

# 2) 確かめられないチェックとして s1-c1（定義が変わってスクリプトが古い）と s2-c2（人の確認）、理由つき
for id in s1-c1 s2-c2; do
  if ! in_group U "$id"; then
    echo "$id が「確かめられない」チェックとして並んでいない" >&2; fail=1
    continue
  fi
  if in_group V "$id"; then
    echo "$id が「確かめられる」側にも並んでいる" >&2; fail=1
  fi
done
if in_group U s1-c1; then
  r="$(reason_of U s1-c1)"
  if ! printf '%s\n' "$r" | grep -qE '定義.*変わ|古い|古く|古か'; then
    echo "s1-c1 の理由（定義が変わってスクリプトが古い）がない: $r" >&2; fail=1
  fi
fi
if in_group U s2-c2; then
  r="$(reason_of U s2-c2)"
  if ! printf '%s\n' "$r" | grep -qE '人の確認|人が確か|人が見|人の手|manual'; then
    echo "s2-c2 の理由（人の確認）がない: $r" >&2; fail=1
  fi
fi

# 3) 確かめられないものは手順を読んで確かめるよう書かれている
if ! grep -qE '(手順|操作).*(読|踏|たど).*確か' "$WORK/task.md"; then
  echo "確かめられないものは手順を読んで確かめる、という指示がない" >&2; fail=1
fi

exit "$fail"
