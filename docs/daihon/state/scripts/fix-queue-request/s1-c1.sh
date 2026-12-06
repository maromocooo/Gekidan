#!/usr/bin/env bash
# daihon-check: fix-queue-request/s1-c1
# def-hash: sha256:e7f9708b59117db3d8e5adbcc9692138865dc81b937e839940496181f842d1be
# 作るとして入れる: --enqueue を 2 回、--queue と --queue --json、fix-queue.json を確かめる。
set -u

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT がある環境では、目印の無いシェルが要るこのチェックは実行できない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/kantoku" ]; then
  echo "kantoku の実行ファイルが .tools/bin に無い"
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${d}/w" || { echo "NG: 見本 Daihon/examples/v2 を写せない"; exit 1; }
cd "${d}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写した見本で git commit できない"; exit 1; }

export PATH="${ROOT}/.tools/bin:${PATH}"
fail=0

out1="$(kantoku fix --enqueue session-start 2>&1; echo "exit=$?")"
out2="$(kantoku fix --enqueue session-start 2>&1; echo "exit=$?")"
q="$(kantoku fix --queue 2>&1)"
qj="$(kantoku fix --queue --json 2>/dev/null)"

echo "--- 1 回目 ---"; printf '%s\n' "${out1}"
echo "--- 2 回目 ---"; printf '%s\n' "${out2}"
echo "--- --queue ---"; printf '%s\n' "${q}"
echo "--- --queue --json ---"; printf '%s\n' "${qj}"

printf '%s\n' "${out1}" | grep -qx 'exit=0' || { echo "NG: 1 回目の --enqueue session-start が exit=0 でない"; fail=1; }
printf '%s\n' "${out2}" | grep -qx 'exit=0' || { echo "NG: 2 回目の --enqueue session-start が exit=0 でない"; fail=1; }
printf '%s\n' "${out1}" | grep -q 'session-start' || { echo "NG: 1 回目の出力に session-start が無い"; fail=1; }
printf '%s\n' "${out1}" | grep -q '作る' || { echo "NG: 1 回目の出力に「作る」が無い"; fail=1; }
printf '%s\n' "${out2}" | grep -q 'session-start' || { echo "NG: 2 回目の出力に session-start が無い"; fail=1; }

printf '%s\n' "${q}" | grep 'session-start' | grep -q '作る' \
  || { echo "NG: kantoku fix --queue の出力に session-start と「作る」をどちらも含む行が無い"; fail=1; }

n="$(printf '%s\n' "${qj}" | jq '[.. | objects | select(.scenario? == "session-start" and .reason? == "build")] | length' 2>/dev/null)"
if [ "${n:-x}" != "1" ]; then
  echo "NG: --json の出力で scenario が session-start かつ reason が build の項目が 1 つでない（${n:-読めない}）"
  fail=1
fi

f="daihon/state/fix-queue.json"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} ができていない"
  fail=1
else
  echo "--- ${f} ---"; cat "${f}"; echo
  m="$(jq '[.entries[]? | select(.scenario == "session-start")] | length' "${f}" 2>/dev/null)"
  r="$(jq -r '[.entries[]? | select(.scenario == "session-start")][0].reason // ""' "${f}" 2>/dev/null)"
  [ "${m:-x}" = "1" ] || { echo "NG: ${f} の entries の session-start の項目が 1 つでない（${m:-読めない}）"; fail=1; }
  [ "${r}" = "build" ] || { echo "NG: ${f} の session-start の reason が build でない（${r}）"; fail=1; }
fi

exit "${fail}"
