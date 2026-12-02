#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s6-c1
# def-hash: sha256:fe35e1297fc4235b27865a7bad9f63dd08c51f743347874df6b705b123670459
# .daihon.toml も台本も無い空のフォルダで、.daihon.toml と台本を新しく作る偽の Sakka を
# sakka write で動かし、そのフォルダで git が始まり、作った .daihon.toml と台本が
# commit に入って、commit されずに残るものが無いことを確かめる。
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v sakka >/dev/null 2>&1 || { echo "sakka が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
[ -d "$HOME/Gekidan/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

TRY="$HOME/Gekidan/.tmp/try-autocommit-init"
GITCONFIG="$HOME/Gekidan/.tmp/try-autocommit.gitconfig"
OUT="$(mktemp "$HOME/Gekidan/.tmp/s6-c1-out.XXXXXX")"
cleanup() { cd "$HOME/Gekidan" 2>/dev/null; rm -rf "$TRY" "$GITCONFIG" "$OUT"; }
trap cleanup EXIT

fail() {
  echo "落ちた: $*"
  echo "--- この操作の sakka write の出力 ---"; cat "$OUT"
  exit 1
}

# 準備（定義どおり）
rm -rf "$TRY" && mkdir "$TRY" \
  && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "$GITCONFIG" \
  && cd "$TRY" \
  || { echo "準備に失敗"; exit 77; }

# 操作（.daihon.toml と台本を新しく作る偽の Sakka）
GIT_CONFIG_GLOBAL="$GITCONFIG" \
  SAKKA_AGENT_CMD="sh -c 'cp -R ~/Gekidan/Daihon/examples/v2/. . && rm -rf daihon/state'" \
  sakka write --root . >"$OUT" 2>&1
code=$?
echo "（sakka write の終了コード: ${code}）"

# 期待 1: 終了コード 0
[ "$code" -eq 0 ] || fail "終了コードが 0 でない: ${code}"

# 期待 2: git rev-parse --show-toplevel がそのフォルダを指す
top="$(git rev-parse --show-toplevel 2>&1)"
want="$(cd "$TRY" && pwd -P)"
top_real="$(cd "$top" 2>/dev/null && pwd -P)"
[ "$top_real" = "$want" ] || fail "git rev-parse --show-toplevel がそのフォルダを指していない: ${top}"

# 期待 3: HEAD に .daihon.toml・daihon/spec.md・daihon/scenarios.md がある
tree="$(git ls-tree -r --name-only HEAD 2>&1)" || fail "git ls-tree HEAD に失敗: ${tree}"
for f in .daihon.toml daihon/spec.md daihon/scenarios.md; do
  printf '%s\n' "$tree" | grep -Fxq "$f" || fail "HEAD に ${f} が無い（ls-tree: $(printf '%s' "$tree" | tr '\n' ' ')）"
done

# 期待 4: git status --short は何も出さない
st="$(git status --short 2>&1)"
[ -z "$st" ] || fail "git status --short が何か出した: ${st}"

echo "通った: そのフォルダで git が始まり、.daihon.toml と台本が commit に入り、残りは無い"
exit 0
