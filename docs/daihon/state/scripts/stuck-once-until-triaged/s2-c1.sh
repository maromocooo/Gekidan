#!/usr/bin/env bash
# daihon-check: stuck-once-until-triaged/s2-c1
# def-hash: sha256:9d3e77b4f5ea6212e5f40698c64c410250fed11f42a2bfb6e9fd54e6a3982465
# s1-c1 の状態（しきい値 0 分で 25 回見張る）を一時フォルダで作り直し、発見と詰まりの
# 知らせの数を控えてから、f-…-session-start-stuck-1 を [declined] と仕分けて 5 回見張る。
# 増えた発見が 1 つ以下、増えた知らせが 1 つ以下、仕分けていない発見が 1 つ以下かを確かめる。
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
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/stuck-once-s2c1.XXXXXX")"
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

watch_n() {
  local n="$1" i=1
  while [ "${i}" -le "${n}" ]; do
    PATH="${bin}:${PATH}" kantoku watch --root . --once --scenario session-start --force --no-model >/dev/null 2>&1
    i=$((i + 1))
  done
}

count_findings() {
  ls daihon/state/findings 2>/dev/null | grep -c 'session-start-stuck'
}
count_notices() {
  if [ -f .kantoku/notifications.jsonl ]; then
    jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl | wc -l | tr -d ' '
  else
    echo 0
  fi
}

# --- s1-c1 の状態を作る ---
watch_n 25

first="$(ls daihon/state/findings 2>/dev/null | grep 'session-start-stuck-1\.json$' | head -n 1)"
first="${first%.json}"
if [ -z "${first}" ]; then
  echo "NG: s1-c1 の手順のあと、f-…-session-start-stuck-1 の発見ができていない"
  exit 1
fi

# --- s2-c1 ---
f0="$(count_findings)"
n0="$(count_notices)"

printf '%s\n' "- \`${first}\` [declined]: 試しの仕分け" >> daihon/triage.md

watch_n 5

f1="$(count_findings)"
n1="$(count_notices)"
list="$(ls daihon/state/findings 2>/dev/null | grep 'session-start-stuck')"

ng=0

df=$((f1 - f0))
if [ "${df}" -gt 1 ]; then
  echo "NG: 仕分けのあと session-start-stuck の発見が ${df} 個増えた（${f0} → ${f1}: $(echo ${list})）"
  ng=1
fi

dn=$((n1 - n0))
if [ "${dn}" -gt 1 ]; then
  echo "NG: 仕分けのあと詰まりの知らせが ${dn} 個増えた（${n0} → ${n1}）"
  ng=1
fi

nuntriaged=0
untriaged=""
for f in ${list}; do
  id="${f%.json}"
  if ! grep -qF "\`${id}\`" daihon/triage.md; then
    nuntriaged=$((nuntriaged + 1))
    untriaged="${untriaged} ${id}"
  fi
done
if [ "${nuntriaged}" -gt 1 ]; then
  echo "NG: 仕分けていない session-start-stuck の発見が 1 つより多い（${nuntriaged} 個:${untriaged}）"
  ng=1
fi

echo "findings ${f0} -> ${f1}, stuck-notices ${n0} -> ${n1}, untriaged ${nuntriaged}"
exit "${ng}"
