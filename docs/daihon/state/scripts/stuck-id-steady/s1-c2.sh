#!/usr/bin/env bash
# daihon-check: stuck-id-steady/s1-c2
# def-hash: sha256:828de32144563058e7b04d2010db55c1977a42b860b24f936c4819e67ef1c7ab
# s1-c1 の写し（25 回落とし、発見を [declined] と仕分けて、さらに 5 回落とす）を作り直してから、
# 本物の sample-cli で 1 回見張って s1-c1 が passed になるかを読み、偽の sample-cli でまた 2 回見張る。
# 知らせの id が 2 つで、2 つ目が s1-c1 で控えた id と違い watch/session-start を含み、発見が 2 つかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

example="${HOME}/Gekidan/Daihon/examples/v2"
real_bin="${HOME}/Gekidan/Daihon/examples/sample-project"
if [ ! -d "${example}" ] || [ ! -x "${real_bin}/sample-cli" ]; then
  echo "試験台の見本（Daihon/examples/v2 と sample-project/sample-cli）が無いので実行できない" >&2
  exit 77
fi
for c in kantoku jq git; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので実行できない" >&2
    exit 77
  fi
done

if [ -d "${HOME}/Gekidan/.tmp" ]; then
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/stuck-id-s1c2.XXXXXX")"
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

watch_fake() {
  local n="$1" i=1
  while [ "${i}" -le "${n}" ]; do
    PATH="${bin}:${PATH}" kantoku watch --root . --once --scenario session-start --force --no-model >/dev/null 2>&1
    i=$((i + 1))
  done
}

stuck_ids() {
  if [ -f .kantoku/notifications.jsonl ]; then
    jq -r 'select(.kind == "stuck") | .data.id' .kantoku/notifications.jsonl
  fi
}

# --- s1-c1 の写しを作る ---
watch_fake 25
kept="$(stuck_ids | head -n 1)"
if [ -z "${kept}" ]; then
  echo "NG: s1-c1 の手順（25 回の見張り）で詰まりの知らせが出ず、控える id が無い"
  exit 1
fi
found="$(ls daihon/state/findings 2>/dev/null | grep 'session-start-stuck' | head -n 1)"
found="${found%.json}"
if [ -z "${found}" ]; then
  echo "NG: s1-c1 の手順（25 回の見張り）で session-start-stuck の発見ができない"
  exit 1
fi
printf '%s\n' "- \`${found}\` [declined]: 試しの仕分け" >> daihon/triage.md
watch_fake 5

before="$(stuck_ids)"

# --- s1-c2: 本物の sample-cli で 1 回 ---
ng=0
PATH="${real_bin}:${PATH}" kantoku watch --root . --once --scenario session-start --force --no-model >/dev/null 2>&1
state="$(jq -r '.checks["s1-c1"].result.state' daihon/state/scenarios/session-start.json 2>/dev/null)"
if [ "${state}" != "passed" ]; then
  echo "NG: 本物の sample-cli で見張ったあとの s1-c1 の state が passed でなく「${state}」だった"
  ng=1
fi

# --- 偽の sample-cli でまた 2 回 ---
watch_fake 2

ids="$(stuck_ids)"
nids="$(printf '%s\n' "${ids}" | grep -c -v '^$')"
second="$(printf '%s\n' "${ids}" | grep -v '^$' | sed -n 2p)"
if [ "${nids}" != "2" ]; then
  echo "NG: 知らせの id が 2 つでなく ${nids} 個だった（$(printf '%s ' ${ids})）"
  ng=1
fi
if [ -z "${second}" ]; then
  echo "NG: 2 つ目の知らせの id が無い"
  ng=1
else
  if [ "${second}" = "${kept}" ]; then
    echo "NG: 2 つ目の知らせの id が s1-c1 で控えた id（${kept}）と同じだった"
    ng=1
  fi
  case "${second}" in
    *watch/session-start*) ;;
    *) echo "NG: 2 つ目の知らせの id（${second}）に watch/session-start が無い"; ng=1 ;;
  esac
  if printf '%s\n' "${before}" | grep -qxF "${second}"; then
    echo "NG: 2 つ目の知らせ（${second}）は、通ったあとの落ち続けで出たものでなく、s1-c1 の写しの時点（仕分けたあとの 5 回の見張り）ですでに出ていた（s1-c1 の控えは ${kept}。通ったあとの 2 回では新しい知らせが出ていない）"
    ng=1
  fi
fi

nfind="$(ls daihon/state/findings 2>/dev/null | grep -c 'session-start-stuck')"
if [ "${nfind}" != "2" ]; then
  echo "NG: session-start-stuck の発見が 2 つでなく ${nfind} だった"
  ng=1
fi

exit "${ng}"
