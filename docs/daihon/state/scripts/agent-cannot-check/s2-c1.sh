#!/usr/bin/env bash
# daihon-check: agent-cannot-check/s2-c1
# def-hash: sha256:f6b9ed49505e7a616a4da5fe80625e2717f5ece02f3d1868fec908a5dd723f19
# 見本の写しで、状態の記録の書き手を worker に書き換えたあと daihon validate が
# 終了コード 1 で、session-start.json に V2-STATE-JSON のエラーを出すか確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
if [ ! -d "${src}" ]; then
  echo "見本 Daihon/examples/v2 が見つからないため、この環境では確かめられない"
  exit 77
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon コマンドが見つからないため、この環境では確かめられない"
  exit 77
fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-agentcheck-s2c1.XXXXXX")"
trap 'rm -rf "${d}"' EXIT

# 前のステップ（s1-c1）と同じ準備
w="${d}/try-agentcheck"
cp -R "${src}" "${w}" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${w}" || { echo "NG: 写した先に移れない"; exit 1; }
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }
daihon init-integration claude >/dev/null 2>&1 \
  || { echo "NG: 準備の daihon init-integration claude が失敗した"; exit 1; }

# このチェックの操作
f="daihon/state/scenarios/session-start.json"
git checkout -q -- daihon || { echo "NG: git checkout -- daihon が失敗した"; exit 1; }
perl -0pi -e 's/"by": "script"/"by": "worker"/' "${f}" \
  || { echo "NG: perl での書き換えが失敗した"; exit 1; }
if ! grep -qF '"by": "worker"' "${f}"; then
  echo "NG: ${f} の書き手を worker に書き換えられなかった（見本に \"by\": \"script\" がない）"
  exit 1
fi

out="$(daihon validate 2>&1)"
code=$?
echo "${out}"

fail=0
if [ "${code}" -ne 1 ]; then
  echo "NG: daihon validate の終了コードが 1 でない（${code}）"
  fail=1
fi
line="$(printf '%s\n' "${out}" | grep -F "${f}" | grep -F "V2-STATE-JSON" | head -n 1)"
if [ -z "${line}" ]; then
  echo "NG: ${f} に V2-STATE-JSON のエラーが出ていない"
  fail=1
else
  if ! printf '%s\n' "${line}" | grep -qF "エラー"; then
    echo "NG: ${f} の V2-STATE-JSON がエラーとして出ていない"
    fail=1
  fi
  if ! printf '%s\n' "${line}" | grep -qF "worker"; then
    echo "NG: ${f} の V2-STATE-JSON のエラーが worker という書き手を受け付けない内容になっていない"
    fail=1
  fi
fi

exit "${fail}"
