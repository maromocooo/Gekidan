#!/usr/bin/env bash
# daihon-check: agent-cannot-check/s1-c1
# def-hash: sha256:f8e2fd973683c552abd3201d4e90d3e84c3bdfb45f82e72b26688a1d13af2ecd
# daihon init-integration claude が終了コード 0 で、CLAUDE.md に
# 「台本には書き込まない」と「チェックの印や状態は Kantoku が付ける」決まりが入るか確かめる。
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
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-agentcheck-s1c1.XXXXXX")"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-agentcheck"
cp -R "${src}" "${w}" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${w}" || { echo "NG: 写した先に移れない"; exit 1; }
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

out="$(daihon init-integration claude 2>&1)"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "${out}"
  echo "NG: daihon init-integration claude の終了コードが 0 でない（${code}）"
  exit 1
fi

if [ ! -f CLAUDE.md ]; then
  echo "NG: CLAUDE.md が作られていない"
  exit 1
fi

cat CLAUDE.md

fail=0
if ! grep -qF "台本には書き込まない" CLAUDE.md; then
  echo "NG: CLAUDE.md に「台本には書き込まない」が入っていない"
  fail=1
fi
if ! grep -qF "チェックの印や状態は Kantoku が付ける" CLAUDE.md; then
  echo "NG: CLAUDE.md に、チェックの印や状態は Kantoku が付けるという決まりが入っていない"
  fail=1
fi

exit "${fail}"
