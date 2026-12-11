#!/usr/bin/env bash
# daihon-check: stuck-id-steady/s1-c1
# def-hash: sha256:c435e8cc48030ac1967305f05862fce14938fa189eb83ed8f4603221ff89d6c3
# 落ち続ける session-start を 25 回見張り、詰まりの知らせの id が 1 つで watch/session-start を
# 含むことを確かめる。その発見を [declined] と仕分けてさらに 5 回見張り、発見も知らせも 1 のままかを確かめる。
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
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/stuck-id-s1c1.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

work="${d}/try-stuck-id"
bin="${d}/stuck-id-bin"

cp -R "${example}" "${work}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${work}" || { echo "NG: 写した先に入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写した先で git の準備ができない"; exit 1; }
mkdir -p .kantoku "${bin}"
printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 0}}' > .kantoku/notices.json
printf '#!/bin/sh\nexit 1\n' > "${bin}/sample-cli"
chmod +x "${bin}/sample-cli"

watch_n() {
  local n="$1" i=1
  while [ "${i}" -le "${n}" ]; do
    PATH="${bin}:${PATH}" kantoku watch --root . --once --scenario session-start --force --no-model >/dev/null 2>&1
    i=$((i + 1))
  done
}

ng=0

# --- 25 回見張る ---
watch_n 25

if [ -f .kantoku/notifications.jsonl ]; then
  ids="$(jq -r 'select(.kind == "stuck") | .data.id' .kantoku/notifications.jsonl)"
else
  ids=""
fi
nids="$(printf '%s\n' "${ids}" | grep -v '^$' | sort -u | wc -l | tr -d ' ')"
if [ "${nids}" != "1" ]; then
  echo "NG: 25 回見張ったあとの詰まりの知らせの id が 1 つでなく ${nids} 個だった（$(echo ${ids})）"
  ng=1
fi
if ! printf '%s\n' "${ids}" | grep -qF 'watch/session-start'; then
  echo "NG: 詰まりの知らせの id に watch/session-start が無い（$(echo ${ids})）"
  ng=1
fi

found="$(ls daihon/state/findings 2>/dev/null | grep 'session-start-stuck' | head -n 1)"
found="${found%.json}"
if [ -z "${found}" ]; then
  echo "NG: 25 回見張ったあと、session-start-stuck の発見が無い"
  exit 1
fi

# --- 仕分けて、さらに 5 回見張る ---
printf '%s\n' "- \`${found}\` [declined]: 試しの仕分け" >> daihon/triage.md

watch_n 5

nfind="$(ls daihon/state/findings 2>/dev/null | grep -c 'session-start-stuck')"
if [ "${nfind}" != "1" ]; then
  echo "NG: 仕分けたあとの 5 回で、session-start-stuck の発見が 1 のままでなく ${nfind} になった（$(ls daihon/state/findings 2>/dev/null | grep 'session-start-stuck' | tr '\n' ' ')）"
  ng=1
fi

if [ -f .kantoku/notifications.jsonl ]; then
  nnote="$(jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl | wc -l | tr -d ' ')"
  after_ids="$(jq -r 'select(.kind == "stuck") | .data.id' .kantoku/notifications.jsonl)"
else
  nnote=0
  after_ids=""
fi
if [ "${nnote}" != "1" ]; then
  echo "NG: 仕分けたあとの 5 回で、詰まりの知らせが 1 のままでなく ${nnote} になった（$(echo ${after_ids})）"
  ng=1
fi

exit "${ng}"
