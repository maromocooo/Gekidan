#!/usr/bin/env bash
# daihon-check: fix-queue-request/s2-c1
# def-hash: sha256:fddff7e0dd685a26f73cf54fb07098429ad80a18a9006bea27c76497c4fde384
# 作るとして入れたシナリオが見張りのあとも残り、--dequeue で外れ、2 回目の --dequeue は断られることを確かめる。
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

enq="$(kantoku fix --enqueue session-start 2>&1; echo "exit=$?")"
echo "--- --enqueue ---"; printf '%s\n' "${enq}"

SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}" \
  kantoku watch --once --no-model > "${d}/watch.txt" 2>&1
echo "--- watch（exit=$?、末尾）---"; tail -n 20 "${d}/watch.txt"

qj1="$(kantoku fix --queue --json 2>/dev/null)"
dq1="$(kantoku fix --dequeue session-start 2>&1; echo "exit=$?")"
qj2="$(kantoku fix --queue --json 2>/dev/null)"
dq2="$(kantoku fix --dequeue session-start 2>&1; echo "exit=$?")"

echo "--- 見張りのあとの --queue --json ---"; printf '%s\n' "${qj1}"
echo "--- 1 回目の --dequeue ---"; printf '%s\n' "${dq1}"
echo "--- そのあとの --queue --json ---"; printf '%s\n' "${qj2}"
echo "--- 2 回目の --dequeue ---"; printf '%s\n' "${dq2}"

n1="$(printf '%s\n' "${qj1}" | jq '[.. | objects | select(.scenario? == "session-start" and .reason? == "build")] | length' 2>/dev/null)"
case "${n1:-x}" in
  ''|x|0|*[!0-9]*) echo "NG: 見張りのあとの --json に、scenario が session-start で reason が build の項目が無い（${n1:-読めない}）"; fail=1 ;;
esac

printf '%s\n' "${dq1}" | grep -qx 'exit=0' || { echo "NG: 1 回目の --dequeue session-start が exit=0 でない"; fail=1; }

n2="$(printf '%s\n' "${qj2}" | jq '[.. | objects | select(.scenario? == "session-start")] | length' 2>/dev/null)"
if [ "${n2:-x}" != "0" ]; then
  echo "NG: 1 回目の --dequeue のあとの --json に session-start の項目が残っている（${n2:-読めない}）"
  fail=1
fi

c2="$(printf '%s\n' "${dq2}" | sed -n 's/^exit=\([0-9][0-9]*\)$/\1/p' | tail -n 1)"
if [ -z "${c2}" ] || [ "${c2}" = "0" ]; then
  echo "NG: 2 回目の --dequeue session-start の終了コードが 0 でないことになっていない（exit=${c2:-読めない}）"
  fail=1
fi

exit "${fail}"
