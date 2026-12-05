#!/usr/bin/env bash
# daihon-check: fix-verify-pending/s1-c5
# def-hash: sha256:b58435154496f264ead96d8242367a5a5b25d377643badaa3471f1e71c703353
# 落ちたチェックが無く検証待ちだけの写しで、--scenario なしの kantoku fix --dry-run が
# 検証待ちのシナリオと打ち方を 1 行で出し、タスクを作らないことを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }

ROOT="$(pwd)"
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-fixpending5"
out="${d}/out.txt"

cp -R "${ROOT}/Daihon/examples/v2" "${w}" || exit 1
cd "${w}" || exit 1
jq 'del(.checks["s2-c1"])' daihon/state/scenarios/session-handoff.json > s.json || exit 1
mv s.json daihon/state/scenarios/session-handoff.json || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

KANTOKU_WORKER=none kantoku fix --dry-run > "${out}" 2>"${d}/err.txt"
code=$?
echo "exit=${code}"
cat "${out}"

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: 終了コードが 0 でない (${code})"
  sed 's/^/  stderr: /' "${d}/err.txt"
  fail=1
fi

if ! grep -qF '落ちている auto のチェックはありません' "${out}"; then
  echo "NG: 「落ちている auto のチェックはありません」が無い"
  fail=1
fi

n="$(grep -F '検証待ち' "${out}" | grep -F 'session-start' | grep -F 'session-handoff' | grep -cF 'kantoku fix --scenario')"
if [ "${n}" -ne 1 ]; then
  echo "NG: 検証待ち・session-start・session-handoff・kantoku fix --scenario をどれも含む行が 1 行でない (${n} 行)"
  fail=1
fi

tasks="$(ls .kantoku/tasks/ 2>/dev/null)"
if [ -n "${tasks}" ]; then
  echo "NG: .kantoku/tasks/ が空でない: ${tasks}"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
