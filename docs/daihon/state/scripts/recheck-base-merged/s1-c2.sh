#!/usr/bin/env bash
# daihon-check: recheck-base-merged/s1-c2
# def-hash: sha256:549a54116c153f2bfad957bb4e545849e26e9270a44c722993d65885cc135a39
# 前の回（開発役が list を壊した修正ループ）の変更を commit せずに残したまま、
# 2 回目の修正ループを --json 付きでもう 1 度回し、merge が blocked で、
# session-start/s1-c2 が newly_failed にだけ出て、順番待ちに入らないことを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU="${ROOT}/Kantoku/target/release/kantoku"
elif command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
else
  echo "kantoku が見つからない" >&2
  exit 77
fi
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
SAMPLE="${ROOT}/Daihon/examples/sample-project"
[ -x "${SAMPLE}/sample-cli" ] || { echo "sample-cli が見つからない" >&2; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が見つからない" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# s1-c1 と同じ偽物（list だけ何も出さない sample-cli）と、それを置く開発役
T="${d}/tools"
mkdir -p "${T}"
printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/sample-cli" "$@"\n' "${SAMPLE}" > "${T}/sample-cli-no-list"
chmod +x "${T}/sample-cli-no-list"
printf 'mkdir -p bin\ncp "%s/sample-cli-no-list" bin/sample-cli\n' "${T}" > "${T}/break-list.sh"

W="${d}/try-rbase1"
cp -R "${ROOT}/Daihon/examples/v2" "${W}"
cd "${W}" || exit 1
git init -q
git add -A
git -c user.name=kantoku-verify -c user.email=verify@example.invalid commit -qm base || { echo "base の commit に失敗" >&2; exit 1; }

RUNPATH="${W}/bin:${SAMPLE}:${PATH}"

# 1 回目の修正ループ（開発役が list を壊す。判定は merge しない）
SAMPLE_CLI_FULL=1 PATH="${RUNPATH}" "${KANTOKU}" fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${T}/break-list.sh" > "${d}/fix1.log" 2>&1
# 変更を commit しないまま 2 回目の修正ループ（s1-c1 の操作）
SAMPLE_CLI_FULL=1 PATH="${RUNPATH}" "${KANTOKU}" fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:touch fixed.txt" > "${d}/fix2.log" 2>&1

# このチェックの操作: 同じ 2 回目の修正ループを --json > fix.json 付きでもう 1 度
SAMPLE_CLI_FULL=1 PATH="${RUNPATH}" "${KANTOKU}" fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:touch fixed.txt" --json > fix.json 2> "${d}/fix3.err"
code=$?

fail=0
echo "kantoku fix の終了コード: ${code}"
if [ "${code}" -eq 0 ]; then
  echo "NG: kantoku fix の終了コードが 0"
  fail=1
fi

if ! jq -e . fix.json >/dev/null 2>&1; then
  echo "NG: fix.json が JSON として読めない"
  head -c 2000 fix.json
  exit 1
fi

jq '{merge, newly_failed, already_failed, queued}' fix.json

merge="$(jq -r '.merge' fix.json)"
if [ "${merge}" != "blocked" ]; then
  echo "NG: merge が \"blocked\" でない: ${merge}"
  fail=1
fi

if ! jq -e 'any(.newly_failed[]?; (if type == "string" then . else tojson end) | contains("session-start/s1-c2"))' fix.json >/dev/null; then
  echo "NG: newly_failed に session-start/s1-c2 が無い"
  fail=1
fi

# "session-start" を含まないことを見れば、session-start/s1-c2 も session-start も無いことになる
if ! jq -e '(.already_failed // []) | tojson | contains("session-start") | not' fix.json >/dev/null; then
  echo "NG: already_failed に session-start が出ている"
  fail=1
fi
if ! jq -e '(.queued // []) | tojson | contains("session-start") | not' fix.json >/dev/null; then
  echo "NG: queued に session-start が出ている"
  fail=1
fi

PATH="${RUNPATH}" "${KANTOKU}" fix --root . --queue > "${d}/queue.out" 2>&1
echo "kantoku fix --queue の出力:"
cat "${d}/queue.out"
if grep -q 'session-start' "${d}/queue.out"; then
  echo "NG: kantoku fix --queue に session-start が出ている"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
