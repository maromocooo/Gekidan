#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s4-c4
# def-hash: sha256:d440fa0d6df73c3f084529d73fba35415256d195506f1036997dbc65da1ac506
# git の名義（名前・メール）が設定されていない状態で sakka write を打ち、
# 締めに「名義がないので commit しなかった」ことと設定のしかたが出て、
# 台本のフォルダに .git はできるが commit は 1 つもないことを確かめる。
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v sakka >/dev/null 2>&1 || { echo "sakka が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
[ -d "$HOME/Gekidan/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

TRY="$HOME/Gekidan/.tmp/try-autocommit-noname"
NEW="$HOME/Gekidan/.tmp/try-autocommit-noname-new.md"
OUT="$(mktemp "$HOME/Gekidan/.tmp/s4-c4-out.XXXXXX")"
cleanup() { cd "$HOME/Gekidan" 2>/dev/null; rm -rf "$TRY" "$NEW" "$OUT"; }
trap cleanup EXIT

fail() {
  echo "落ちた: $*"
  echo "--- この操作の sakka write の出力 ---"; cat "$OUT"
  exit 1
}

# 準備（定義どおり）
rm -rf "$TRY" && cp -R "$HOME/Gekidan/Daihon/examples/v2" "$TRY" \
  && cd "$TRY" \
  && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || { echo "準備に失敗"; exit 77; }

# 操作（git の名義が設定されていない）
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
  SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-noname-new.md daihon/scenarios.md'" \
  sakka write --root . >"$OUT" 2>&1
code=$?
echo "（sakka write の終了コード: ${code}）"

# 期待 1: 締めに、名前かメールが設定されていないので commit しなかったこと
grep -Eq '(名前|メール|名義|user\.name|user\.email).*(設定され|未設定|ない|ありません)|(設定され|未設定).*(名前|メール|名義|user\.name|user\.email)' "$OUT" \
  || fail "名前かメールが設定されていないことを伝える行が無い"
grep -Eiq 'commit.*(しなかった|しません|していません|せず|できません|できなかった|見送)|(しなかった|しません|せず|見送).*commit' "$OUT" \
  || fail "commit しなかったことを伝える行が無い"

# 期待 2: 設定のしかた（git config user.name と git config user.email）
grep -Fq 'git config user.name' "$OUT" || fail "設定のしかた『git config user.name』が出ていない"
grep -Fq 'git config user.email' "$OUT" || fail "設定のしかた『git config user.email』が出ていない"

# 期待 3: .git ができていて、commit は 1 つもない
# （.git が無いと git は親のリポジトリを見てしまうので、test -d .git を先に確かめる）
test -d .git || fail ".git ができていない（git rev-parse --show-toplevel: $(git rev-parse --show-toplevel 2>&1)）"
revs="$(git rev-list --all 2>/dev/null)"
test -z "$revs" || fail "commit がある: $(printf '%s\n' "$revs" | wc -l | tr -d ' ') 個"

echo "通った: 名義なしで commit を見送り、設定のしかたが出て、.git はできて commit は 0 個"
exit 0
