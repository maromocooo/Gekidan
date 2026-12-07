#!/usr/bin/env bash
# daihon-check: virtual-gap/s1-c2
# def-hash: sha256:377b8cf0cd0c1954da619562f3f7d8bf7a3119bfbc0b2e05297b62e44e6199ae
# s1-c1 で記録した仮想テストの穴が、kantoku manual と daihon status の done-notify に出るかを確かめる。
set -u

# 前の手順（s1-c1）の人の記録（by: human）は、目印 DAIHON_AGENT のあるシェルからはできない決まり。
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT の付いたシェルでは前の手順（人の記録）ができないため、この環境では確かめられない"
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
if [ -x "${root}/Kantoku/target/release/kantoku" ]; then
  kantoku_bin="${root}/Kantoku/target/release/kantoku"
elif command -v kantoku >/dev/null 2>&1; then
  kantoku_bin="$(command -v kantoku)"
else
  echo "kantoku が見つからない"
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

# 前の手順（s1-c1）: 実機の s1-c1 の失敗を、仮想の s1-c2 と対にして記録する
out="$(cd "${w}" && "${daihon_bin}" check done-notify s1-c1 --fail --reason '許可したのに通知が出ない' --gap s1-c2 2>&1)"
code=$?
echo "${out}"
if [ "${code}" -ne 0 ]; then
  echo "NG: 前の手順の daihon check が終了コード ${code} で終わった"
  exit 1
fi

fail=0

# kantoku manual
manual="$(cd "${w}" && "${kantoku_bin}" manual --root . 2>&1)"
mcode=$?
echo "--- kantoku manual（終了コード ${mcode}）"
echo "${manual}"

# 「■ done-notify」の段落（次の「■」か、字下げのない行まで）を取り出す
manual_block="$(printf '%s\n' "${manual}" | awk '
  /^■ / { inb = ($2 == "done-notify:") ; if (inb) { print; next } }
  inb && /^[^ ]/ { inb = 0 }
  inb { print }
')"
if [ -z "${manual_block}" ]; then
  echo "NG: kantoku manual に done-notify の段落が出ない"
  fail=1
else
  gap_line="$(printf '%s\n' "${manual_block}" | grep -F '仮想テストの穴: 仮想では s1-c2 が通った（script、' | grep -F '）のに、実機の s1-c1 が落ちた（許可したのに通知が出ない）')"
  if [ -z "${gap_line}" ]; then
    echo "NG: kantoku manual の done-notify に「仮想テストの穴: 仮想では s1-c2 が通った（script、…）のに、実機の s1-c1 が落ちた（許可したのに通知が出ない）」が出ない"
    fail=1
  fi
fi

# daihon status
status="$(cd "${w}" && "${daihon_bin}" status 2>&1)"
scode=$?
echo "--- daihon status（終了コード ${scode}）"
echo "${status}"

# done-notify の行と、それに続く字下げの深い行を取り出す
status_block="$(printf '%s\n' "${status}" | awk '
  /^  \[P[0-9]\] / { inb = ($2 == "done-notify") ; if (inb) { print; next } }
  inb && !/^      / { inb = 0 }
  inb { print }
')"
if [ -z "${status_block}" ]; then
  echo "NG: daihon status に done-notify のシナリオが出ない"
  fail=1
else
  head_line="$(printf '%s\n' "${status_block}" | head -n 1)"
  if ! printf '%s\n' "${head_line}" | grep -q 'done-notify  *止まっている'; then
    echo "NG: daihon status の done-notify が「止まっている」になっていない"
    fail=1
  fi
  if ! printf '%s\n' "${status_block}" | grep -Eq '仮想テストの穴 1( |$)'; then
    echo "NG: daihon status の done-notify に「仮想テストの穴 1」が出ない"
    fail=1
  fi
fi

exit "${fail}"
