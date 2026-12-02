#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s5-c2
# def-hash: sha256:ec4fb033346f57277b4bf5add78cf989d952a8ab110b062ebf2f311654029685
# s1-c1・s2-c1・s4-c1・s4-c2・s4-c3・s5-c1 の続き: 決まった案を返す偽のエージェントで
# sakka add を走らせて、1 行の追加でも commit されることを確かめる。
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v sakka >/dev/null 2>&1 || { echo "sakka が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
[ -d "$HOME/Gekidan/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

TRY="$HOME/Gekidan/.tmp/try-autocommit"
NEW="$HOME/Gekidan/.tmp/try-autocommit-new.md"
ADD="$HOME/Gekidan/.tmp/try-autocommit-add.json"
CFG="$HOME/Gekidan/.tmp/try-autocommit.gitconfig"
OUT1="$(mktemp "$HOME/Gekidan/.tmp/s5-c2-out1.XXXXXX")"
OUT2="$(mktemp "$HOME/Gekidan/.tmp/s5-c2-out2.XXXXXX")"
OUT3="$(mktemp "$HOME/Gekidan/.tmp/s5-c2-out3.XXXXXX")"
OUT4="$(mktemp "$HOME/Gekidan/.tmp/s5-c2-out4.XXXXXX")"
OUT5="$(mktemp "$HOME/Gekidan/.tmp/s5-c2-out5.XXXXXX")"
OUT6="$(mktemp "$HOME/Gekidan/.tmp/s5-c2-out6.XXXXXX")"
OUT7="$(mktemp "$HOME/Gekidan/.tmp/s5-c2-out7.XXXXXX")"
cleanup() { rm -f "$OUT1" "$OUT2" "$OUT3" "$OUT4" "$OUT5" "$OUT6" "$OUT7"; }
trap cleanup EXIT

fail() {
  echo "落ちた: $*"
  echo "--- 前提（s1-c1）の sakka write の出力 ---"; cat "$OUT1"
  echo "--- 前提（s2-c1）の sakka write の出力 ---"; cat "$OUT2"
  echo "--- 前提（s4-c1）の sakka write の出力 ---"; cat "$OUT3"
  echo "--- 前提（s4-c2）の sakka write の出力 ---"; cat "$OUT4"
  echo "--- 前提（s4-c3）の sakka write の出力 ---"; cat "$OUT5"
  echo "--- 前提（s5-c1）の sakka consult の出力 ---"; cat "$OUT6"
  echo "--- この操作の sakka add の出力 ---"; cat "$OUT7"
  exit 1
}

# 前提 1（s1-c1 の操作を定義どおりに再現する。続くチェックのためにフォルダは残す）
rm -rf "$TRY" "$NEW" && cp -R "$HOME/Gekidan/Daihon/examples/v2" "$TRY" \
  && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "$CFG" \
  && cd "$TRY" \
  && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || { echo "準備に失敗"; exit 77; }
GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" \
  sakka write --root . >"$OUT1" 2>&1
echo "（前提 1 の sakka write の終了コード: $?）"

# 前提でこのフォルダに git ができていないと、以降の git（前提 2 の git add を含む）は親の Gekidan を
# 見てしまう。その場合は続きの状態を作れないので、親を触らないようにここで落とす。
top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
here="$(pwd -P)"
if [ "$top" != "$here" ]; then
  cnt="$(git rev-list --count HEAD 2>/dev/null || echo '?')"
  fail "前提の sakka write のあとも、このフォルダで git が始まっていない（見えているのは別のリポジトリで、git rev-list --count HEAD は ${cnt}）。続きの状態を作れない"
fi

# 前提 2（s2-c1 の操作を定義どおりに再現する）
perl -pe 's/^## 見送り/- \x60session-tag\x60 [P3] \@solo-dev: セッションに目印を付ける\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || { echo "新しい一覧の準備に失敗"; exit 77; }
GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md && echo >> daihon/state/approvals.json && echo >> .daihon.toml && git add daihon/state/approvals.json .daihon.toml'" \
  sakka write --root . >"$OUT2" 2>&1
echo "（前提 2 の sakka write の終了コード: $?）"

# 前提 3（s4-c1 の操作を定義どおりに再現する。一覧を壊す偽の Sakka）
GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'echo - broken >> daihon/scenarios.md'" \
  sakka write --root . >"$OUT3" 2>&1
echo "（前提 3 の sakka write の終了コード: $?）"

# 前提 4（s4-c2 の操作を定義どおりに再現する。壊した 1 行を消して戻し、何も書かない偽の Sakka）
perl -0777 -pi -e 's/^- broken\n\z//m' daihon/scenarios.md || fail "前提の、壊した 1 行を戻す perl が失敗"
GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD=true \
  sakka write --root . >"$OUT4" 2>&1
echo "（前提 4 の sakka write の終了コード: $?）"

# 前提 5（s4-c3 の操作を定義どおりに再現する。1 行足す偽の Sakka を --no-commit 付きで）
perl -pe 's/^## 見送り/- \x60session-color\x60 [P3] \@solo-dev: セッションに色を付けて見分ける\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || { echo "新しい一覧の準備に失敗"; exit 77; }
GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" \
  sakka write --root . --no-commit >"$OUT5" 2>&1
echo "（前提 5 の sakka write の終了コード: $?）"

# 前提 6（s5-c1 の操作を定義どおりに再現する。s4-c3 の行を戻し、1 行足す偽の Sakka を sakka consult で）
perl -0777 -pi -e 's/^- \x60session-color\x60 [^\n]*\n\n//m' daihon/scenarios.md \
  || fail "前提の、s4-c3 で足した行を消す perl が失敗"
perl -pe 's/^## 見送り/- \x60session-pin\x60 [P3] \@solo-dev: よく使うセッションを一覧の上に留める\n\n## 見送り/' daihon/scenarios.md > "$NEW" \
  || fail "前提の、新しい一覧を作る perl が失敗"
GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" \
  sakka consult --spike notify-permission --root . >"$OUT6" 2>&1
echo "（前提 6 の sakka consult の終了コード: $?）"

# 操作（定義どおり、決まった案を返す偽のエージェントで sakka add を走らせる）
printf '%s\n' '{"id": "session-note", "priority": "P3", "personas": ["solo-dev"], "summary": "セッションにひとことメモを残す", "group": "セッション", "risk": [], "after": [], "tags": [], "declined": false, "reason": null, "priority_rationale": "あると助かる程度", "overlaps": []}' > "$ADD" \
  || fail "決まった案の JSON を書けない"
GIT_CONFIG_GLOBAL="$CFG" SAKKA_AGENT_ONESHOT_CMD="sh -c 'cat ~/Gekidan/.tmp/try-autocommit-add.json'" \
  sakka add "セッションにメモを残したい" --yes --root . >"$OUT7" 2>&1
code=$?
echo "（sakka add の終了コード: ${code}）"

short="$(git rev-parse --short HEAD 2>&1)" || fail "git rev-parse --short HEAD が失敗: $short"
echo "git rev-parse --short HEAD: $short"
subject="$(git log -1 --format=%s 2>&1)" || fail "git log -1 が失敗: $subject"
echo "git log -1 --format=%s: $subject"

# 期待 1: 終了コード 0
[ "$code" = "0" ] || fail "終了コードが 0 でない: $code"

# 期待 2: 足したシナリオの 1 行が出る
grep -qF '+ session-note [P3] @solo-dev: セッションにひとことメモを残す' "$OUT7" \
  || fail "「+ session-note [P3] @solo-dev: セッションにひとことメモを残す」が出ていない"

# 期待 3: git rev-parse --short HEAD と同じ短い番号が出る
[ -n "$short" ] || fail "git rev-parse --short HEAD が空"
grep -qwF "$short" "$OUT7" \
  || fail "git rev-parse --short HEAD と同じ短い番号（${short}）が出ていない"

# 期待 4: git log -1 --format=%s は sakka: で始まって session-note を含む
case "$subject" in
  sakka:*) ;;
  *) fail "git log -1 --format=%s が「sakka:」で始まっていない: $subject" ;;
esac
case "$subject" in
  *session-note*) ;;
  *) fail "git log -1 --format=%s が「session-note」を含んでいない: $subject" ;;
esac

echo "通った: 終了コード 0 で、「+ session-note …」と短い番号（${short}）が出て、最新の commit は「sakka:」で始まり session-note を含む"
exit 0
