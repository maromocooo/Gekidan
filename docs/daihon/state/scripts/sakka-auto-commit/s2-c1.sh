#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s2-c1
# def-hash: sha256:1474a60e07d58d86d2a3a6a1b42b7b6b6be2848c1c4d2ccddd22ec57d095b81e
# s1-c1 の続き: 一覧に 1 行足し、状態（state/approvals.json）と設定（.daihon.toml）も書き換えて
# git add までする偽の Sakka を走らせ、commit に台本の中身だけが入ることを確かめる。
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v sakka >/dev/null 2>&1 || { echo "sakka が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
[ -d "$HOME/Gekidan/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

TRY="$HOME/Gekidan/.tmp/try-autocommit"
NEW="$HOME/Gekidan/.tmp/try-autocommit-new.md"
CFG="$HOME/Gekidan/.tmp/try-autocommit.gitconfig"
OUT1="$(mktemp "$HOME/Gekidan/.tmp/s2-c1-out1.XXXXXX")"
OUT2="$(mktemp "$HOME/Gekidan/.tmp/s2-c1-out2.XXXXXX")"
cleanup() { rm -f "$OUT1" "$OUT2"; }
trap cleanup EXIT

fail() {
  echo "落ちた: $*"
  echo "--- 前提（s1-c1）の sakka write の出力 ---"; cat "$OUT1"
  echo "--- この操作の sakka write の出力 ---"; cat "$OUT2"
  exit 1
}

# 前提（s1-c1 の操作を定義どおりに再現する。続くチェックのためにフォルダは残す）
rm -rf "$TRY" "$NEW" && cp -R "$HOME/Gekidan/Daihon/examples/v2" "$TRY" \
  && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "$CFG" \
  && cd "$TRY" \
  && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || { echo "準備に失敗"; exit 77; }

GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" \
  sakka write --root . >"$OUT1" 2>&1
echo "（前提の sakka write の終了コード: $?）"

# 前提でこのフォルダに git ができていないと、以降の git は親の Gekidan を見てしまう。
# その場合は commit が 2 つにはなりえないので、親を触らないようにここで落とす。
top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
here="$(pwd -P)"
if [ "$top" != "$here" ]; then
  cnt="$(git rev-list --count HEAD 2>/dev/null || echo '?')"
  fail "前提の sakka write のあとも、このフォルダで git が始まっていない（見えているのは別のリポジトリで、git rev-list --count HEAD は ${cnt}）。commit が 2 つにならない"
fi

# 操作（定義どおり、同じフォルダで続けて打つ）
perl -pe 's/^## 見送り/- \x60session-tag\x60 [P3] \@solo-dev: セッションに目印を付ける\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || { echo "新しい一覧の準備に失敗"; exit 77; }
GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md && echo >> daihon/state/approvals.json && echo >> .daihon.toml && git add daihon/state/approvals.json .daihon.toml'" \
  sakka write --root . >"$OUT2" 2>&1
echo "（sakka write の終了コード: $?）"

count="$(git rev-list --count HEAD 2>&1)" || fail "git rev-list が失敗: $count"
names="$(git show --name-only --format= HEAD 2>&1)" || fail "git show が失敗: $names"
subj="$(git log -1 --format=%s 2>&1)" || fail "git log -1 が失敗: $subj"
st="$(git status --short 2>&1)" || fail "git status が失敗: $st"

echo "git rev-list --count HEAD: $count"
echo "git show --name-only --format= HEAD:"; printf '%s\n' "$names" | sed 's/^/  /'
echo "git log -1 --format=%s: $subj"
echo "git status --short:"; printf '%s\n' "$st" | sed 's/^/  /'

# 期待 1: commit が 2 つ
[ "$count" = "2" ] || fail "git rev-list --count HEAD が 2 でない: $count"

# 期待 2: HEAD の commit のファイルは daihon/scenarios.md だけ
files="$(printf '%s\n' "$names" | grep -v '^[[:space:]]*$' || true)"
[ "$files" = "daihon/scenarios.md" ] || fail "git show --name-only が daihon/scenarios.md だけではない: $(printf '%s' "$files" | tr '\n' ' ')"

# 期待 3: メッセージは sakka: で始まり session-tag を含む
case "$subj" in sakka:*) ;; *) fail "git log -1 --format=%s が sakka: で始まらない: $subj" ;; esac
case "$subj" in *session-tag*) ;; *) fail "git log -1 --format=%s に session-tag が入っていない: $subj" ;; esac

# 期待 4: state/approvals.json と .daihon.toml は commit されずに git status に残っている
printf '%s\n' "$st" | grep -q '^.. daihon/state/approvals\.json$' \
  || fail "git status --short に daihon/state/approvals.json が残っていない"
printf '%s\n' "$st" | grep -q '^.. \.daihon\.toml$' \
  || fail "git status --short に .daihon.toml が残っていない"

echo "通った: 2 つ目の sakka: の commit は daihon/scenarios.md だけで、state/approvals.json と .daihon.toml は commit されずに残った"
exit 0
