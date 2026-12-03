#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s1-c1
# def-hash: sha256:094d0f4618963b444ea721a2e09c8ca24a1525cfefb324a6a22a8d5eda627e82
# git でないフォルダ（親の Gekidan で無視された .tmp の下）で偽の Sakka が一覧に 1 行足す
# → 終了コード 0、そのフォルダに .git ができ、締めに形式チェック・追加行・HEAD の短い番号が出る。
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v sakka >/dev/null 2>&1 || { echo "sakka が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
[ -d "$HOME/Gekidan/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

TRY="$HOME/Gekidan/.tmp/try-autocommit"
NEW="$HOME/Gekidan/.tmp/try-autocommit-new.md"
CFG="$HOME/Gekidan/.tmp/try-autocommit.gitconfig"
OUT="$(mktemp "$HOME/Gekidan/.tmp/s1-c1-out.XXXXXX")"
cleanup() { rm -f "$OUT"; }
trap cleanup EXIT

fail() { echo "落ちた: $*"; echo "--- sakka の出力 ---"; cat "$OUT"; exit 1; }

# 操作（定義どおり）
rm -rf "$TRY" "$NEW" && cp -R "$HOME/Gekidan/Daihon/examples/v2" "$TRY" \
  && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "$CFG" \
  && cd "$TRY" \
  && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || { echo "準備に失敗"; exit 77; }

GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" \
  sakka write --root . >"$OUT" 2>&1
rc=$?

# 期待 1: 終了コード 0
[ "$rc" -eq 0 ] || fail "終了コードが ${rc}（期待は 0）"

# 期待 2: .git ができ、show-toplevel がそのフォルダを指す
[ -e "$TRY/.git" ] || fail "$TRY/.git ができていない"
top="$(git -C "$TRY" rev-parse --show-toplevel 2>/dev/null)" || fail "git rev-parse --show-toplevel が失敗"
[ "$(cd "$top" && pwd -P)" = "$(cd "$TRY" && pwd -P)" ] || fail "show-toplevel が $top を指している（期待はそのフォルダ）"

# 期待 3: 締めに形式チェックの結果と追加行
grep -qF '形式チェック（v2）: エラー 0 件、警告 2 件' "$OUT" || fail "形式チェック（v2）: エラー 0 件、警告 2 件 が出ていない"
grep -qF '+ session-rename [P3] @solo-dev: セッションの名前を後から変える' "$OUT" || fail "+ session-rename の行が出ていない"

# 期待 4: git rev-parse --short HEAD と同じ短い番号が出る
short="$(git -C "$TRY" rev-parse --short HEAD 2>/dev/null)" || fail "HEAD が無い（commit されていない）"
[ -n "$short" ] || fail "HEAD の短い番号が取れない"
grep -qF "$short" "$OUT" || fail "HEAD の短い番号 $short が締めに出ていない"

echo "通った: .git ができ、締めに形式チェック・session-rename の行・$short が出た"
exit 0
