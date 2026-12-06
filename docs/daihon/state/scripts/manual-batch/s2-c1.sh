#!/usr/bin/env bash
# daihon-check: manual-batch/s2-c1
# def-hash: sha256:d30585892c271de3098bff866e2489cb7be3360754422e1b3d83ecbcfc456676
# Daihon/examples/v2 を一時フォルダに写し、Step 1 の操作（manual / --json / --notify 2 回）のあと
# `daihon check done-notify s2-c2 --pass --device '内蔵ディスプレイ'` と `kantoku manual --root .` を打ち、
# 終了コード 0・リストが「1 件」で s2-c2 が消える・state の s2-c2 が by: human / device: 内蔵ディスプレイ / passed
# であることを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

ROOT="$(pwd)"
src="${ROOT}/Daihon/examples/v2"
if [ ! -d "${src}/daihon" ]; then src="${HOME}/Gekidan/Daihon/examples/v2"; fi
if [ ! -d "${src}/daihon" ]; then echo "見本 Daihon/examples/v2 が見つからない" >&2; exit 77; fi
for t in kantoku daihon git jq; do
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

# Step 1 と同じ操作を先に踏む
kantoku manual --root . >/dev/null 2>&1
kantoku manual --root . --json >/dev/null 2>&1
kantoku manual --root . --notify >/dev/null 2>&1
kantoku manual --root . --notify >/dev/null 2>&1

fail=0
ng() { echo "NG: $1"; fail=1; }

cout="$(daihon check done-notify s2-c2 --pass --device '内蔵ディスプレイ' 2>&1)"
ccode=$?
printf '%s\n' "${cout}"
if [ "${ccode}" -ne 0 ]; then ng "daihon check done-notify s2-c2 --pass が終了コード ${ccode} で終わった"; fi

out="$(kantoku manual --root . 2>&1)"
mcode=$?
printf '%s\n' "${out}"
if [ "${mcode}" -ne 0 ]; then ng "kantoku manual --root . が終了コード ${mcode} で終わった"; fi

printf '%s\n' "${out}" | grep -qF '人の確認リスト（1 件' || ng "リストが「1 件」になっていない"
if printf '%s\n' "${out}" | grep -qE '^ *- s2-c2 |daihon check done-notify s2-c2 '; then
  ng "リストに s2-c2 がまだ残っている"
fi

st="daihon/state/scenarios/done-notify.json"
if [ ! -f "${st}" ]; then
  ng "${st} がない"
else
  r="$(jq -r '.checks["s2-c2"].result // empty | [.state, .by, (.evidence.device // "")] | @tsv' "${st}" 2>/dev/null)"
  state="$(printf '%s' "${r}" | cut -f1)"
  by="$(printf '%s' "${r}" | cut -f2)"
  dev="$(printf '%s' "${r}" | cut -f3)"
  [ "${state}" = "passed" ] || ng "state の s2-c2 が passed でない（${state}）"
  [ "${by}" = "human" ] || ng "state の s2-c2 が by: human でない（${by}）"
  [ "${dev}" = "内蔵ディスプレイ" ] || ng "state の s2-c2 の device が 内蔵ディスプレイ でない（${dev}）"
fi

exit "${fail}"
