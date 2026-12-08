#!/usr/bin/env bash
# daihon-check: stuck-once-until-triaged/s1-c2
# def-hash: sha256:1ff9c9a59d6b1e008336d42632f9a755debd00ac5d9f372fd838e93d147ce964
# s1-c1 の状態（落ち続ける session-start を 25 回見張る）を一時フォルダで作り直し、
# 続けて同じ見張りを 1 回（ふつうの出力）と 1 回（--json）走らせて、
# 発見が f-…-session-start-stuck-1 の 1 つのままで、抑えたことの 1 行が出るかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

example="${HOME}/Gekidan/Daihon/examples/v2"
if [ ! -d "${example}" ]; then
  echo "試験台の見本（Daihon/examples/v2）が無いので実行できない"
  exit 77
fi
for c in kantoku jq git; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので実行できない"
    exit 77
  fi
done

if [ -d "${HOME}/Gekidan/.tmp" ]; then
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/stuck-once-s1c2.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

work="${d}/try-stuck-once"
bin="${d}/stuck-once-bin"

# --- s1-c1 の状態を作る ---
cp -R "${example}" "${work}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${work}" || { echo "NG: 写した先に入れない"; exit 1; }
git init -q && git add -A && git -c user.name=test -c user.email=test@example.invalid commit -qm base \
  || { echo "NG: 写した先で git の準備ができない"; exit 1; }
mkdir -p .kantoku "${bin}"
printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 0}}' > .kantoku/notices.json
printf '#!/bin/sh\nexit 1\n' > "${bin}/sample-cli"
chmod +x "${bin}/sample-cli"

i=1
while [ "${i}" -le 25 ]; do
  PATH="${bin}:${PATH}" kantoku watch --root . --once --scenario session-start --force --no-model >/dev/null 2>&1
  i=$((i + 1))
done

# --- s1-c2 ---
out1="$(PATH="${bin}:${PATH}" kantoku watch --root . --once --scenario session-start --force --no-model 2>&1)"
out2="$(PATH="${bin}:${PATH}" kantoku watch --root . --once --scenario session-start --force --no-model --json 2>&1)"
list="$(ls daihon/state/findings 2>/dev/null | grep 'session-start-stuck')"

ng=0

nfind="$(printf '%s\n' "${list}" | grep -c 'session-start-stuck')"
if [ "${nfind}" != "1" ]; then
  echo "NG: session-start-stuck の発見が 1 つでなく ${nfind} 個ある（$(printf '%s' "${list}" | tr '\n' ' ')）"
  exit 1
fi
id="${list%.json}"
case "${id}" in
  f-*-session-start-stuck-1) ;;
  *)
    echo "NG: 残っている発見が f-…-session-start-stuck-1 でなく ${id} だった"
    ng=1
    ;;
esac

lines="$(printf '%s\n' "${out1}" | grep -F -- "${id}")"
nlines="$(printf '%s\n' "${out1}" | grep -cF -- "${id}")"
if [ "${nlines}" != "1" ]; then
  echo "NG: 1 回目の見張りの出力で、発見 ${id} を含む行が 1 行でなく ${nlines} 行だった"
  ng=1
else
  if ! printf '%s\n' "${lines}" | grep -qF 'session-start'; then
    echo "NG: 1 回目の見張りの出力の ${id} の行に session-start が無い"
    ng=1
  fi
  if ! printf '%s\n' "${lines}" | grep -qF '新しい知らせは出していない'; then
    echo "NG: 1 回目の見張りの出力の ${id} の行に「新しい知らせは出していない」が無い"
    ng=1
  fi
fi

if ! printf '%s\n' "${out2}" | grep -qF -- "${id}"; then
  echo "NG: --json の見張りの出力に発見 ${id} が無い"
  ng=1
fi

exit "${ng}"
