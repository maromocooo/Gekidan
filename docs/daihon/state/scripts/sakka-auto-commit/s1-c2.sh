#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s1-c2
# def-hash: sha256:38d231bc80b6178f3f22c122a24301cda236aba7fef61ab253ad70d8533e089f
# s1-c1 の続き: git でないフォルダで偽の Sakka が書いたあと、
# 最新の commit のメッセージと名義、HEAD の中身、親の Gekidan の最新の commit を確かめる。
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

# 前提（s1-c1 の操作を定義どおりに再現する。続くチェックのためにフォルダは残す）
rm -rf "$TRY" "$NEW" && cp -R "$HOME/Gekidan/Daihon/examples/v2" "$TRY" \
  && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "$CFG" \
  && cd "$TRY" \
  && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || { echo "準備に失敗"; exit 77; }

GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" \
  sakka write --root . >"$OUT" 2>&1
echo "（前提の sakka write の終了コード: $?）"

fail() { echo "落ちた: $*"; echo "--- 前提の sakka write の出力 ---"; cat "$OUT"; exit 1; }

# 操作（定義どおり、同じフォルダで続けて打つ）
log1="$(git log -1 --format='%s / %an <%ae>' 2>&1)" || fail "git log -1 が失敗: $log1"
tree="$(git ls-tree -r --name-only HEAD 2>&1)" || fail "git ls-tree が失敗: $tree"
parent="$(git -C "$HOME/Gekidan" log -1 --format=%s 2>&1)" || fail "親の git log が失敗: $parent"

echo "1 つ目: $log1"
echo "2 つ目:"; printf '%s\n' "$tree" | sed 's/^/  /'
echo "3 つ目: $parent"

# 期待 1: sakka: で始まり、session-rename を含み、/ sakka-test <sakka-test@example.invalid> で終わる
case "$log1" in sakka:*) ;; *) fail "1 つ目が sakka: で始まらない: $log1" ;; esac
case "$log1" in *session-rename*) ;; *) fail "1 つ目に session-rename が入っていない: $log1" ;; esac
case "$log1" in *'/ sakka-test <sakka-test@example.invalid>') ;; *) fail "1 つ目が / sakka-test <sakka-test@example.invalid> で終わらない: $log1" ;; esac

# 期待 2: daihon/ の下のファイルだけで、daihon/state/ の下と .daihon.toml が無い
[ -n "$tree" ] || fail "2 つ目に何も出ない"
bad="$(printf '%s\n' "$tree" | grep -v '^daihon/' || true)"
[ -z "$bad" ] || fail "2 つ目に daihon/ の外のファイルがある: $(printf '%s' "$bad" | head -5 | tr '\n' ' ')"
st="$(printf '%s\n' "$tree" | grep '^daihon/state/' || true)"
[ -z "$st" ] || fail "2 つ目に daihon/state/ の下のファイルがある: $(printf '%s' "$st" | head -5 | tr '\n' ' ')"
printf '%s\n' "$tree" | grep -q '\(^\|/\)\.daihon\.toml$' && fail "2 つ目に .daihon.toml がある"

# 期待 3: 親の Gekidan の最新の commit は sakka: で始まらない
case "$parent" in sakka:*) fail "3 つ目（親の Gekidan）が sakka: で始まる: $parent" ;; esac

echo "通った: sakka: の commit が sakka-test の名義でそのフォルダにだけでき、中身は daihon/ の下（state/ を除く）だけ"
exit 0
