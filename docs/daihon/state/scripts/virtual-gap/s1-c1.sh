#!/usr/bin/env bash
# daihon-check: virtual-gap/s1-c1
# def-hash: sha256:c92abc371d052af5ab507e00568af73503afde74fc1f014d66b76787ac724fc2
# 実機で落ちた s1-c1 を、仮想で通った s1-c2 と対にして virtual_gaps に記録できるかを確かめる。
set -u

# 人の記録（by: human）は、目印 DAIHON_AGENT のあるシェルからはできない決まり。
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT の付いたシェルでは人の記録ができないため、この環境では確かめられない"
  exit 77
fi

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
if [ -x "${root}/Daihon/target/release/daihon" ]; then
  daihon_bin="${root}/Daihon/target/release/daihon"
elif command -v daihon >/dev/null 2>&1; then
  daihon_bin="$(command -v daihon)"
else
  echo "daihon が見つからない"
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからない"
  exit 77
fi

src="${root}/Daihon/examples/v2"
if [ ! -d "${src}" ]; then
  src="${HOME}/Gekidan/Daihon/examples/v2"
fi
if [ ! -d "${src}" ]; then
  echo "NG: 見本 Daihon/examples/v2 が見つからない"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-gap"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }

state="${w}/daihon/state/scenarios/done-notify.json"
before=0
if [ -f "${state}" ]; then
  before="$(jq '(.virtual_gaps // []) | length' "${state}")" || { echo "NG: 記録前の done-notify.json を読めない"; exit 1; }
fi

out="$(cd "${w}" && "${daihon_bin}" check done-notify s1-c1 --fail --reason '許可したのに通知が出ない' --gap s1-c2 2>&1)"
code=$?
echo "${out}"
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon check の終了コードが 0 でない（${code}）"
  exit 1
fi

cat "${state}" || { echo "NG: done-notify.json を読めない"; exit 1; }

after="$(jq '(.virtual_gaps // []) | length' "${state}")" || { echo "NG: done-notify.json が JSON として読めない"; exit 1; }
if [ "${after}" -ne "$((before + 1))" ]; then
  echo "NG: virtual_gaps の数が 1 つ増えていない（前 ${before}、後 ${after}）"
  exit 1
fi

match="$(jq --argjson n "${before}" --arg reason '許可したのに通知が出ない' '
  [ (.virtual_gaps // [])[$n:][]
    | select(.virtual.check == "s1-c2" and .virtual.by == "script"
             and .real.check == "s1-c1" and .real.by == "human"
             and .real.summary == $reason) ] | length' "${state}")" || { echo "NG: virtual_gaps を調べられない"; exit 1; }
if [ "${match}" -ne 1 ]; then
  echo "NG: 増えた virtual_gaps に、仮想側 s1-c2（by: script）と実機側 s1-c1（by: human、理由「許可したのに通知が出ない」）の対がない"
  exit 1
fi

exit 0
