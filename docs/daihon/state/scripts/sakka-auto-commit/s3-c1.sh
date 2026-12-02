#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s3-c1
# def-hash: sha256:9cade0399077603123fa0c7a0ea3b93d693ede10bc87e53f255add1e31a80426
# s1-c1・s2-c1 の続き: 偽の Sakka で 2 回書いて（session-rename、次に session-tag）2 つの sakka: の commit を
# 作ったあと、`sakka summary --root .` が直前の対話の差分（session-tag だけ）を出すことを確かめる。
# 前提の 2 回は、親の Gekidan で無視された一時フォルダ（.tmp の下）で定義どおりに再現し、終わったら消す。
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v sakka >/dev/null 2>&1 || { echo "sakka が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
[ -d "$HOME/Gekidan/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }
mkdir -p "$HOME/Gekidan/.tmp" || exit 77

WORK="$(mktemp -d "$HOME/Gekidan/.tmp/s3-c1.XXXXXX")" || { echo "一時フォルダを作れない"; exit 77; }
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

TRY="$WORK/try-autocommit"
NEW="$WORK/try-autocommit-new.md"
CFG="$WORK/try-autocommit.gitconfig"
OUT1="$WORK/out1.txt"
OUT2="$WORK/out2.txt"
OUT3="$WORK/out3.txt"
: >"$OUT1"; : >"$OUT2"; : >"$OUT3"

fail() {
  echo "落ちた: $*"
  echo "--- 前提 1（s1-c1）の sakka write の出力 ---"; cat "$OUT1"
  echo "--- 前提 2（s2-c1）の sakka write の出力 ---"; cat "$OUT2"
  echo "--- sakka summary --root . の出力 ---"; cat "$OUT3"
  exit 1
}

# 前提 1（s1-c1 の操作）
cp -R "$HOME/Gekidan/Daihon/examples/v2" "$TRY" \
  && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "$CFG" \
  && cd "$TRY" \
  && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || { echo "準備に失敗"; exit 77; }

GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp \"$NEW\" daihon/scenarios.md'" \
  sakka write --root . >"$OUT1" 2>&1
echo "（前提 1 の sakka write の終了コード: $?）"

# 前提 1 でこのフォルダに git ができていないと、git は親の Gekidan を見てしまう。
# その場合、前提 2 の偽の Sakka の `git add` を親に向けて打たないよう、前提 2 は飛ばす。
top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
here="$(pwd -P)"
own_repo=0
[ "$top" = "$here" ] && own_repo=1

if [ "$own_repo" = 1 ]; then
  # 前提 2（s2-c1 の操作）
  perl -pe 's/^## 見送り/- \x60session-tag\x60 [P3] \@solo-dev: セッションに目印を付ける\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
    || { echo "新しい一覧の準備に失敗"; exit 77; }
  GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp \"$NEW\" daihon/scenarios.md && echo >> daihon/state/approvals.json && echo >> .daihon.toml && git add daihon/state/approvals.json .daihon.toml'" \
    sakka write --root . >"$OUT2" 2>&1
  echo "（前提 2 の sakka write の終了コード: $?）"
else
  echo "（前提 1 のあとも、このフォルダで git が始まっていないので、前提 2 は飛ばした）" >"$OUT2"
fi

# 操作
sakka summary --root . >"$OUT3" 2>&1
echo "（sakka summary の終了コード: $?）"
echo "--- sakka summary --root . の出力 ---"; cat "$OUT3"

if [ "$own_repo" != 1 ]; then
  fail "前提 1 の sakka write のあとも、このフォルダで git が始まっていない（sakka: の commit が無く、直前の対話との差分を出せない）"
fi

# 期待 1: 「今回足した・変えたシナリオ」の見出しが出る
grep -q '今回足した・変えたシナリオ' "$OUT3" \
  || fail "「今回足した・変えたシナリオ」の見出しが出ていない"

# 期待 2: 見出しのあとに session-tag の行が出る
after="$(awk 'f{print} /今回足した・変えたシナリオ/{f=1}' "$OUT3")"
printf '%s\n' "$after" | grep -qF '+ session-tag [P3] @solo-dev: セッションに目印を付ける' \
  || fail "見出しのあとに「+ session-tag [P3] @solo-dev: セッションに目印を付ける」が出ていない"

# 期待 3: session-rename の行は出ない
if grep -qF 'session-rename' "$OUT3"; then
  fail "session-rename の行が出ている: $(grep -F 'session-rename' "$OUT3" | head -n 1)"
fi

echo "通った: sakka summary は直前の対話の差分として session-tag だけを出し、session-rename は出なかった"
exit 0
