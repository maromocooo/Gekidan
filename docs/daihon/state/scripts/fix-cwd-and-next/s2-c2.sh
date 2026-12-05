#!/usr/bin/env bash
# daihon-check: fix-cwd-and-next/s2-c2
# def-hash: sha256:ebad31800fe45e46172ab0197b644c8b77d2e8423fa26a11719019be4b0b720a
# 修正ループの判定が「merge しない」のときは、次の一手（git status）の行を出さないことを確かめる。
# 開発役は list だけ何も出さない偽物の sample-cli を bin/ に置き、session-start を壊す。
set -u

ROOT="$(pwd)"
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "SKIP: kantoku が見つからない"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -x "${ROOT}/Daihon/examples/sample-project/sample-cli" ]; then
  echo "SKIP: Daihon/examples の見本が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

T="${d}/tools"
W="${d}/work"
OUT="${d}/out.txt"
mkdir -p "${T}"

printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/Daihon/examples/sample-project/sample-cli" "$@"\n' "${ROOT}" > "${T}/sample-cli-no-list"
chmod +x "${T}/sample-cli-no-list"
printf 'mkdir -p bin\ncp "%s/sample-cli-no-list" bin/sample-cli\n' "${T}" > "${T}/break-list.sh"

cp -R "${ROOT}/Daihon/examples/v2" "${W}"
cd "${W}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 見本の写しで git の準備に失敗した"; exit 1; }

SAMPLE_CLI_FULL=1 PATH="${PWD}/bin:${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${T}/break-list.sh" > "${OUT}" 2>"${d}/err.txt"
code=$?

status="$(git status --short)"

fail=0
if [ "${code}" -eq 0 ]; then
  echo "NG: kantoku fix の終了コードが 0 だった"
  fail=1
fi

last="$(grep -v '^[[:space:]]*$' "${OUT}" | tail -n 1)"
case "${last}" in
  "判定: merge しない"*) ;;
  *) echo "NG: 標準出力の最後の空でない行が「判定: merge しない」で始まらない: ${last}"; fail=1 ;;
esac

if grep -qF 'git status' "${OUT}"; then
  echo "NG: 標準出力に git status がある: $(grep -F 'git status' "${OUT}" | head -n 1)"
  fail=1
fi

if ! printf '%s\n' "${status}" | grep -qF 'bin/'; then
  echo "NG: git status --short に bin/ が出ない: ${status}"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- stdout ---"; cat "${OUT}"
  echo "--- stderr (末尾) ---"; tail -n 20 "${d}/err.txt"
  exit 1
fi

echo "OK: 終了コード ${code}、最後の行: ${last}、git status に bin/ あり"
exit 0
