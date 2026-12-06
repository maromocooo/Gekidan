#!/usr/bin/env bash
# daihon-check: stuck-notify/s2-c1
# def-hash: sha256:5a3adc02e898740f924d92445bff6ac7addb6da6e0c01a7dc1174437c7d7f352
# 見張りで 1 回目に s1-c1 と s1-c2 が落ちても、まだ notifications.jsonl ができないことを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
src="${HOME}/Gekidan/Daihon/examples/v2"
if ! command -v kantoku >/dev/null 2>&1 || ! command -v git >/dev/null 2>&1 || [ ! -d "${src}" ]; then
  echo "kantoku・git・Daihon/examples/v2 のどれかがない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-stuck"
fb="${d}/fake-bin"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }
mkdir -p .kantoku "${fb}"
printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 1}}' > .kantoku/notices.json
printf '#!/bin/sh\nexit 1\n' > "${fb}/sample-cli"
chmod +x "${fb}/sample-cli"

out="$(PATH="${fb}:${PATH}" kantoku watch --root . --once --scenario session-start --force --no-model 2>&1)"
listing="$(ls .kantoku)"
echo "${out}"
echo "--- ls .kantoku"
echo "${listing}"

ok=0
for c in s1-c1 s1-c2; do
  if ! printf '%s\n' "${out}" | grep -q "session-start/${c}: 落ちた"; then
    echo "NG: 見張りの出力で ${c} が落ちていない"
    ok=1
  fi
done
if printf '%s\n' "${listing}" | grep -qx 'notifications.jsonl'; then
  echo "NG: 1 回目の見張りのあとで、もう notifications.jsonl がある"
  ok=1
fi
exit "${ok}"
