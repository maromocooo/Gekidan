#!/usr/bin/env bash
# daihon-check: manual-batch/s2-c2
# def-hash: sha256:9682d54348c0051fac3aa1284b7eea9cb0efc25edfcfcf3f0e93055a450baf1c
# Daihon/examples/v2 を一時フォルダに写し、Step 1（manual / --json / --notify 2 回）と
# s2-c1（daihon check done-notify s2-c2 --pass と manual）の操作のあと、
# `kantoku manual --root . --notify` を打って「知らせを出しました」と出ることと、
# `wc -l < .kantoku/notifications.jsonl` が 2 になることを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

ROOT="$(pwd)"
src="${ROOT}/Daihon/examples/v2"
if [ ! -d "${src}/daihon" ]; then src="${HOME}/Gekidan/Daihon/examples/v2"; fi
if [ ! -d "${src}/daihon" ]; then echo "見本 Daihon/examples/v2 が見つからない" >&2; exit 77; fi
for t in kantoku daihon git; do
  if ! command -v "${t}" >/dev/null 2>&1; then echo "${t} が見つからない" >&2; exit 77; fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-manual"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || { echo "NG: 写した先に移れない"; exit 1; }
git init -q && git add -A \
  && git -c user.name=kantoku-verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: 写した見本で git の commit を作れない"; exit 1; }

# Step 1 と s2-c1 の操作を先に踏む
kantoku manual --root . >/dev/null 2>&1
kantoku manual --root . --json >/dev/null 2>&1
kantoku manual --root . --notify >/dev/null 2>&1
kantoku manual --root . --notify >/dev/null 2>&1
daihon check done-notify s2-c2 --pass --device '内蔵ディスプレイ' >/dev/null 2>&1 \
  || { echo "NG: 前の操作の daihon check done-notify s2-c2 --pass が失敗した"; exit 1; }
kantoku manual --root . >/dev/null 2>&1

fail=0
ng() { echo "NG: $1"; fail=1; }

out="$(kantoku manual --root . --notify 2>&1)"
code=$?
printf '%s\n' "${out}" | tail -n 3
if ! printf '%s\n' "${out}" | grep -qF '知らせを出しました'; then
  ng "kantoku manual --root . --notify に「知らせを出しました」が出ない（終了コード ${code}）"
fi

if [ ! -f .kantoku/notifications.jsonl ]; then
  ng ".kantoku/notifications.jsonl がない"
else
  lines="$(wc -l < .kantoku/notifications.jsonl | tr -d '[:space:]')"
  echo "notifications.jsonl: ${lines} 行"
  [ "${lines}" = "2" ] || ng "知らせが 2 行ではなく ${lines} 行ある"
fi

exit "${fail}"
