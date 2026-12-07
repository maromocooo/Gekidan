#!/usr/bin/env bash
# daihon-check: rehearsal/s1-c2
# def-hash: sha256:d334d53270e83fcccef2133d79a47bf69fc1e00bcfa7020f676fd7d593611f94
# kantoku rehearse はペルソナが承認後に変更ありなら走らず、理由と次の一手を出す
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
if [ ! -d "${src}" ]; then echo "見本 Daihon/examples/v2 がないので実行できない"; exit 77; fi
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからないので実行できない"; exit 77; fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-rehearsal-s1-c2.XXXXXX")"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-rehearse"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

# 前の手順（s1-c1）を同じ写しで踏んでおく（結果はここでは確かめない）
KANTOKU_STRONG_MODEL=none kantoku rehearse --root . session-start >/dev/null 2>&1

out="$(KANTOKU_STRONG_MODEL=none kantoku rehearse --root . session-handoff 2>&1)"
code=$?
printf '%s\n' "${out}"

ok=0
if [ "${code}" -ne 5 ]; then echo "NG: 終了コードが 5 でない（${code}）"; ok=1; fi
if ! printf '%s\n' "${out}" | grep -q 'ペルソナ `two-machine-dev` が承認後に変更あり'; then
  echo "NG: ペルソナ two-machine-dev が承認後に変更ありであることが出ない"; ok=1; fi
if ! printf '%s\n' "${out}" | grep -qF 'daihon approve persona two-machine-dev'; then
  echo "NG: 次の一手 daihon approve persona two-machine-dev が出ない"; ok=1; fi
exit "${ok}"
