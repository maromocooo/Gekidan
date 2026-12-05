#!/usr/bin/env bash
# daihon-check: write-close-and-allow/s1-c1
# def-hash: sha256:c82ffe44278611e39cc24bf2f0bdf70ac98afd53741ed6b910077c239853c901
# 対話中の人の記録（daihon check / daihon approve）は、sakka write の締めで注意に入らず「人の記録」として出る
set -u

ROOT="$(pwd)"
for t in daihon sakka; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "${t} の実行ファイルが無いので実行できない"
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "Daihon/examples/v2 が無いので実行できない"
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない"; exit 77; }

mkdir -p "${ROOT}/.tmp"
W="$(mktemp -d "${ROOT}/.tmp/try-write-human.XXXXXX")"
trap 'rm -rf "${W}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本の写しが作れない"; exit 1; }
cd "${W}/app" || { echo "NG: 写しに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗した"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" \
SAKKA_AGENT_CMD="sh -c 'daihon check done-notify s2-c2 --pass --device test-display && daihon approve persona two-machine-dev'" \
  sakka write --root . --no-commit > "${W}/out1.txt" 2>&1
echo $? > "${W}/out1.code"

fail=0
code="$(tr -d '[:space:]' < "${W}/out1.code")"
if [ "${code}" != "0" ]; then
  echo "NG: sakka write の終了コードが 0 でない（${code}）"
  fail=1
fi
if grep -q "Sakka が書かない場所" "${W}/out1.txt"; then
  echo "NG: out1.txt に「Sakka が書かない場所」を含む行がある: $(grep -m1 "Sakka が書かない場所" "${W}/out1.txt")"
  fail=1
fi
if ! grep -q "人の記録" "${W}/out1.txt"; then
  echo "NG: out1.txt に「人の記録」を含む行が無い"
  fail=1
fi
if [ ! -f "${W}/app/daihon/state/scenarios/done-notify.json" ]; then
  echo "NG: daihon/state/scenarios/done-notify.json が出ていない"
  fail=1
fi
if [ ! -f "${W}/app/daihon/state/approvals.json" ]; then
  echo "NG: daihon/state/approvals.json が出ていない"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out1.txt ---"
  cat "${W}/out1.txt"
  exit 1
fi
exit 0
