#!/usr/bin/env bash
# daihon-check: stuck-once-until-triaged/s1-c1
# def-hash: sha256:0a7606813c5ed07e4f57507ea14121bee5904729f74135fd68b2e8ee70b9c76d
# 落ち続ける session-start を 25 回見張り、history が 20 件で、
# 「止まっている」の発見と詰まりの知らせがどちらも 1 つだけかを確かめる。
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
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/stuck-once-s1c1.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

work="${d}/try-stuck-once"
bin="${d}/stuck-once-bin"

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

ng=0

hist="$(jq '.checks["s1-c1"].history | length' daihon/state/scenarios/session-start.json 2>/dev/null)"
if [ "${hist}" != "20" ]; then
  echo "NG: s1-c1 の history の数が 20 でなく ${hist:-（読めない）} だった"
  ng=1
fi

nfind="$(ls daihon/state/findings 2>/dev/null | grep -c 'session-start-stuck')"
if [ "${nfind}" != "1" ]; then
  echo "NG: session-start-stuck の発見が 1 つでなく ${nfind} 個あった（$(ls daihon/state/findings 2>/dev/null | grep 'session-start-stuck' | tr '\n' ' ')）"
  ng=1
fi

if [ -f .kantoku/notifications.jsonl ]; then
  nnote="$(jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl | wc -l | tr -d ' ')"
else
  nnote=0
fi
if [ "${nnote}" != "1" ]; then
  echo "NG: 詰まり（stuck）の知らせが 1 つでなく ${nnote} 個あった"
  ng=1
fi

exit "${ng}"
