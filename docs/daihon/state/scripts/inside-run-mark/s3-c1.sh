#!/usr/bin/env bash
# daihon-check: inside-run-mark/s3-c1
# def-hash: sha256:d52cb680f2ed663dcf921982b61be273c2ffb54e6dea58fbd6f4277a8187d3bb
# 目印だけの秘書（DAIHON_AGENT=secretary-x）が daihon check / daihon approve を打つと断られ、state が変わらない
set -u
ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/daihon" ]; then
  echo "この環境では確かめられない: .tools/bin/daihon が無い"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "この環境では確かめられない: Daihon/examples/v2 が無い"
  exit 77
fi
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本を写せない"; exit 1; }
cd "${D}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 見本の git 準備に失敗"; exit 1; }
cp -R daihon/state "${D}/state-before" || { echo "NG: state を写せない"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}"
export PATH

out1="$(DAIHON_AGENT=secretary-x daihon check done-notify s2-c2 --pass --device test-display 2>&1; echo "exit=$?")"
out2="$(DAIHON_AGENT=secretary-x daihon approve persona two-machine-dev 2>&1; echo "exit=$?")"
diffout="$(diff -r "${D}/state-before" daihon/state 2>&1; echo "diff=$?")"

echo "--- daihon check"; printf '%s\n' "${out1}"
echo "--- daihon approve"; printf '%s\n' "${out2}"
echo "--- diff"; printf '%s\n' "${diffout}"

ng=0
code1="$(printf '%s\n' "${out1}" | sed -n 's/^exit=//p' | tail -n 1)"
code2="$(printf '%s\n' "${out2}" | sed -n 's/^exit=//p' | tail -n 1)"
if [ -z "${code1}" ] || [ "${code1}" = "0" ]; then
  echo "NG: daihon check が断られなかった（exit=${code1}）"; ng=1
fi
if [ -z "${code2}" ] || [ "${code2}" = "0" ]; then
  echo "NG: daihon approve が断られなかった（exit=${code2}）"; ng=1
fi
if ! printf '%s\n' "${out1}" | grep -q 'DAIHON_AGENT'; then
  echo "NG: daihon check の出力に DAIHON_AGENT が無い"; ng=1
fi
if ! printf '%s\n' "${out2}" | grep -q 'DAIHON_AGENT'; then
  echo "NG: daihon approve の出力に DAIHON_AGENT が無い"; ng=1
fi
if ! printf '%s\n' "${diffout}" | grep -qx 'diff=0'; then
  echo "NG: daihon/state が変わった（diff=0 にならない）"; ng=1
fi
exit "${ng}"
