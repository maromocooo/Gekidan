#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s4-c3
# def-hash: sha256:8cd6383b223264b2067cec3c912effeea2630cebbedfcbacab363f5da3d9603e
# s1-c1・s2-c1・s4-c1・s4-c2 の続き: 一覧に 1 行足す偽の Sakka を --no-commit 付きで走らせて、
# 足したものは締めに出るが commit はされず、変更が作業ツリーに残ることを確かめる。
# 注意: 全角の文字の直前の変数は、bash が名前の一部と読むことがあるので必ず ${...} で囲む。
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"

command -v sakka >/dev/null 2>&1 || { echo "sakka が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
[ -d "$HOME/Gekidan/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }
mkdir -p "$HOME/Gekidan/.tmp" || { echo "一時フォルダを作れない"; exit 77; }

TRY="$HOME/Gekidan/.tmp/try-autocommit"
NEW="$HOME/Gekidan/.tmp/try-autocommit-new.md"
CFG="$HOME/Gekidan/.tmp/try-autocommit.gitconfig"
OUT1="$(mktemp "$HOME/Gekidan/.tmp/s4-c3-out1.XXXXXX")"
OUT2="$(mktemp "$HOME/Gekidan/.tmp/s4-c3-out2.XXXXXX")"
OUT3="$(mktemp "$HOME/Gekidan/.tmp/s4-c3-out3.XXXXXX")"
OUT4="$(mktemp "$HOME/Gekidan/.tmp/s4-c3-out4.XXXXXX")"
OUT5="$(mktemp "$HOME/Gekidan/.tmp/s4-c3-out5.XXXXXX")"
cleanup() { rm -f "${OUT1}" "${OUT2}" "${OUT3}" "${OUT4}" "${OUT5}"; }
trap cleanup EXIT

fail() {
  echo "落ちた: $*"
  echo "--- 前提（s1-c1）の sakka write の出力 ---"; cat "${OUT1}"
  echo "--- 前提（s2-c1）の sakka write の出力 ---"; cat "${OUT2}"
  echo "--- 前提（s4-c1）の sakka write の出力 ---"; cat "${OUT3}"
  echo "--- 前提（s4-c2）の sakka write の出力 ---"; cat "${OUT4}"
  echo "--- この操作の sakka write の出力 ---"; cat "${OUT5}"
  exit 1
}

# 前提 1（s1-c1 の操作を定義どおりに再現する。続くチェックのためにフォルダは残す）
rm -rf "${TRY}" "${NEW}" && cp -R "$HOME/Gekidan/Daihon/examples/v2" "${TRY}" \
  && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "${CFG}" \
  && cd "${TRY}" \
  && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "${NEW}" \
  || { echo "準備に失敗"; exit 77; }
GIT_CONFIG_GLOBAL="${CFG}" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" \
  sakka write --root . >"${OUT1}" 2>&1
echo "（前提 1 の sakka write の終了コード: $?）"

# 前提でこのフォルダに git ができていないと、以降の git は親の Gekidan を見てしまう。
# その場合は「2 のまま」になりえないので、親を触らないようにここで落とす。
top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
here="$(pwd -P)"
if [ "${top}" != "${here}" ]; then
  cnt="$(git rev-list --count HEAD 2>/dev/null || echo '?')"
  fail "前提の sakka write のあとも、このフォルダで git が始まっていない（見えているのは別のリポジトリで、git rev-list --count HEAD は ${cnt}）。commit が 2 つの状態を作れない"
fi

# 前提 2（s2-c1 の操作を定義どおりに再現する）
perl -pe 's/^## 見送り/- \x60session-tag\x60 [P3] \@solo-dev: セッションに目印を付ける\n\n## 見送り/' daihon/scenarios.md > "${NEW}" \
  || { echo "新しい一覧の準備に失敗"; exit 77; }
GIT_CONFIG_GLOBAL="${CFG}" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md && echo >> daihon/state/approvals.json && echo >> .daihon.toml && git add daihon/state/approvals.json .daihon.toml'" \
  sakka write --root . >"${OUT2}" 2>&1
echo "（前提 2 の sakka write の終了コード: $?）"

# 前提 3（s4-c1 の操作を定義どおりに再現する。一覧を壊す偽の Sakka）
GIT_CONFIG_GLOBAL="${CFG}" SAKKA_AGENT_CMD="sh -c 'echo - broken >> daihon/scenarios.md'" \
  sakka write --root . >"${OUT3}" 2>&1
echo "（前提 3 の sakka write の終了コード: $?）"

# 前提 4（s4-c2 の操作を定義どおりに再現する。末尾に足した 1 行だけを消して戻し、何も書かない偽の Sakka）
perl -0777 -pi -e 's/^- broken\n\z//m' daihon/scenarios.md \
  || fail "前提の perl（壊れた 1 行を消す）が失敗"
GIT_CONFIG_GLOBAL="${CFG}" SAKKA_AGENT_CMD=true \
  sakka write --root . >"${OUT4}" 2>&1
echo "（前提 4 の sakka write の終了コード: $?）"

before="$(git rev-list --count HEAD 2>&1)" || fail "git rev-list が失敗: ${before}"
[ "${before}" = "2" ] || fail "前提のあとの git rev-list --count HEAD が 2 でない: ${before}"

# 操作（定義どおり、一覧に 1 行足す偽の Sakka を --no-commit 付きで）
perl -pe 's/^## 見送り/- \x60session-color\x60 [P3] \@solo-dev: セッションに色を付けて見分ける\n\n## 見送り/' daihon/scenarios.md > "${NEW}" \
  || { echo "新しい一覧の準備に失敗"; exit 77; }
GIT_CONFIG_GLOBAL="${CFG}" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" \
  sakka write --root . --no-commit >"${OUT5}" 2>&1
code=$?
echo "（sakka write の終了コード: ${code}）"

count="$(git rev-list --count HEAD 2>&1)" || fail "git rev-list が失敗: ${count}"
echo "git rev-list --count HEAD: ${count}"
status="$(git status --short daihon/scenarios.md 2>&1)" || fail "git status が失敗: ${status}"
echo "git status --short daihon/scenarios.md: [${status}]"

# 期待 1: 終了コード 0
[ "${code}" = "0" ] || fail "終了コードが 0 でない: ${code}"

# 期待 2: 締めに足したシナリオの 1 行が出る
grep -qF '+ session-color [P3] @solo-dev: セッションに色を付けて見分ける' "${OUT5}" \
  || fail "「+ session-color [P3] @solo-dev: セッションに色を付けて見分ける」が出ていない"

# 期待 3: commit は 2 つのまま
[ "${count}" = "2" ] || fail "git rev-list --count HEAD が 2 のままでない: ${count}"

# 期待 4: git status --short daihon/scenarios.md が「 M daihon/scenarios.md」を出す
printf '%s\n' "${status}" | grep -qxF ' M daihon/scenarios.md' \
  || fail "git status --short daihon/scenarios.md が「 M daihon/scenarios.md」を出していない: [${status}]"

echo "通った: 終了コード 0 で、「+ session-color …」が出て、commit は 2 つのまま、daihon/scenarios.md は「 M」で残っている"
exit 0
