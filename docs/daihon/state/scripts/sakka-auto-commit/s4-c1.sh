#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s4-c1
# def-hash: sha256:1f9055653494a1c8d1f21437170f2b07cdb5cfb841baef32a8b3c44b52a0ad41
# s1-c1・s2-c1 の続き: 一覧を壊す偽の Sakka を走らせ、形式チェックにエラーがあるときは
# commit せず、そのことが締めに出ることを確かめる。
# 変数は必ず ${...} で囲む（直後に全角の文字が続くと、ロケールによって変数名の一部と読まれるため）。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

command -v sakka >/dev/null 2>&1 || { echo "sakka が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
[ -d "${HOME}/Gekidan/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

TRY="${HOME}/Gekidan/.tmp/try-autocommit"
NEW="${HOME}/Gekidan/.tmp/try-autocommit-new.md"
CFG="${HOME}/Gekidan/.tmp/try-autocommit.gitconfig"
mkdir -p "${HOME}/Gekidan/.tmp"
OUT1="$(mktemp "${HOME}/Gekidan/.tmp/s4-c1-out1.XXXXXX")"
OUT2="$(mktemp "${HOME}/Gekidan/.tmp/s4-c1-out2.XXXXXX")"
OUT3="$(mktemp "${HOME}/Gekidan/.tmp/s4-c1-out3.XXXXXX")"
cleanup() { rm -f "${OUT1}" "${OUT2}" "${OUT3}"; }
trap cleanup EXIT

fail() {
  echo "落ちた: $*"
  echo "--- 前提（s1-c1）の sakka write の出力 ---"; cat "${OUT1}"
  echo "--- 前提（s2-c1）の sakka write の出力 ---"; cat "${OUT2}"
  echo "--- この操作の sakka write の出力 ---"; cat "${OUT3}"
  exit 1
}

# 前提 1（s1-c1 の操作を定義どおりに再現する。続くチェックのためにフォルダは残す）
rm -rf "${TRY}" "${NEW}" && cp -R "${HOME}/Gekidan/Daihon/examples/v2" "${TRY}" \
  && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "${CFG}" \
  && cd "${TRY}" \
  && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "${NEW}" \
  || { echo "準備に失敗"; exit 77; }
GIT_CONFIG_GLOBAL="${CFG}" SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" \
  sakka write --root . >"${OUT1}" 2>&1
rc=$?
echo "（前提 1 の sakka write の終了コード: ${rc}）"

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
rc=$?
echo "（前提 2 の sakka write の終了コード: ${rc}）"

before="$(git rev-list --count HEAD 2>&1)" || fail "git rev-list が失敗: ${before}"
[ "${before}" = "2" ] || fail "前提のあとの git rev-list --count HEAD が 2 でない: ${before}"

# 操作（定義どおり、一覧を壊す偽の Sakka）
GIT_CONFIG_GLOBAL="${CFG}" SAKKA_AGENT_CMD="sh -c 'echo - broken >> daihon/scenarios.md'" \
  sakka write --root . >"${OUT3}" 2>&1
code=$?
echo "（sakka write の終了コード: ${code}）"

count="$(git rev-list --count HEAD 2>&1)" || fail "git rev-list が失敗: ${count}"
echo "git rev-list --count HEAD: ${count}"

# 期待 1: 終了コード 1
[ "${code}" = "1" ] || fail "終了コードが 1 でない: ${code}"

# 期待 2: エラーが 1 件以上の形式チェックの結果が出る
grep -Eq '形式チェック.*エラー[[:space:]]*[1-9][0-9]*[[:space:]]*件' "${OUT3}" \
  || fail "エラーが 1 件以上の形式チェックの結果が出ていない"

# 期待 3: 形式チェックにエラーがあるので commit しなかったことを伝える行が出る
grep -E '(commit|コミット)' "${OUT3}" \
  | grep -E '(しなかった|しません|していません|しない|せず|できなかった|見送)' \
  | grep -Eq '(形式チェック|エラー)' \
  || fail "形式チェックにエラーがあるので commit しなかったことを伝える行が出ていない"

# 期待 4: commit は 2 つのまま
[ "${count}" = "2" ] || fail "git rev-list --count HEAD が 2 のままでない: ${count}"

echo "通った: 終了コード 1 で、エラーのある形式チェックの結果と commit しなかったことが出て、commit は 2 つのまま"
exit 0
