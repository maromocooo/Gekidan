#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s1-c2
# def-hash: sha256:dc5ed6c8a096670c11166fc32d59a8b116b63f56254f2e07bdb7745e4a7e759a
# s1-c1 の続き: できた commit の件名と名義、commit に入ったファイル、
# 親の Gekidan のどの commit にも一時フォルダのファイルが入っていないことを確かめる。
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v sakka >/dev/null 2>&1 || { echo "sakka が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
[ -d "$HOME/Gekidan/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }
git -C "$HOME/Gekidan" rev-parse --git-dir >/dev/null 2>&1 || { echo "親の Gekidan が git でない"; exit 77; }

TRY="$HOME/Gekidan/.tmp/try-autocommit"
NEW="$HOME/Gekidan/.tmp/try-autocommit-new.md"
CFG="$HOME/Gekidan/.tmp/try-autocommit.gitconfig"
OUT="$(mktemp "$HOME/Gekidan/.tmp/s1-c2-out.XXXXXX")"
cleanup() { rm -f "$OUT"; }
trap cleanup EXIT

fail() { echo "落ちた: $*"; echo "--- 前提（s1-c1）の sakka write の出力 ---"; cat "$OUT"; exit 1; }

# 前提（s1-c1 の操作を定義どおりに再現する。続くチェックのためにフォルダは残す）
rm -rf "$TRY" "$NEW" && cp -R "$HOME/Gekidan/Daihon/examples/v2" "$TRY" \
  && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "$CFG" \
  && cd "$TRY" \
  && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || { echo "準備に失敗"; exit 77; }

GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" \
  sakka write --root . >"$OUT" 2>&1
echo "（前提の sakka write の終了コード: $?）"

# 操作 1: git log -1 --format='%s / %an <%ae>'
log1="$(git log -1 --format='%s / %an <%ae>' 2>&1)" || fail "git log -1 が失敗: $log1"
echo "git log -1: $log1"
case "$log1" in sakka:*) ;; *) fail "件名が sakka: で始まらない: $log1" ;; esac
case "$log1" in *session-rename*) ;; *) fail "件名に session-rename が無い: $log1" ;; esac
case "$log1" in *'/ sakka-test <sakka-test@example.invalid>') ;; *) fail "名義で終わらない: $log1" ;; esac

# 操作 2: git ls-tree -r --name-only HEAD
tree="$(git ls-tree -r --name-only HEAD 2>&1)" || fail "git ls-tree が失敗: $tree"
echo "--- git ls-tree -r --name-only HEAD ---"; echo "$tree"
[ -n "$tree" ] || fail "commit にファイルが 1 つも無い"
while IFS= read -r f; do
  case "$f" in
    daihon/state/*) fail "daihon/state/ の下のファイルが入っている: $f" ;;
    daihon/*) ;;
    *) fail "daihon/ の下でないファイルが入っている: $f" ;;
  esac
done <<EOF
$tree
EOF
# .daihon.toml は上の「daihon/ の下でない」で弾かれるが、念のため名指しでも見る
printf '%s\n' "$tree" | grep -qxF '.daihon.toml' && fail ".daihon.toml が入っている"

# 操作 3: git -C ~/Gekidan log --all --format=%h -- .tmp/try-autocommit
parent="$(git -C "$HOME/Gekidan" log --all --format=%h -- .tmp/try-autocommit 2>&1)" \
  || fail "親の Gekidan の git log が失敗: $parent"
[ -z "$parent" ] || fail "親の Gekidan の commit に一時フォルダのファイルが入っている: $(printf '%s' "$parent" | tr '\n' ' ')"

echo "通った: 件名と名義が期待どおり、commit は daihon/ の下（state/ を除く）だけ、親の Gekidan には何も入っていない"
exit 0
