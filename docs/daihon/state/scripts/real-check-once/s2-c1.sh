#!/usr/bin/env bash
# daihon-check: real-check-once/s2-c1
# def-hash: sha256:5984a45b4e2140d54b516f18290615144e3713d9e1a8a72142b960e12bf2815d
# s1-c1 と同じ準備（見本の done-notify の s1-c1 から土台確認の記録を外す）のあと、
# daihon check done-notify s1-c1 --pass --device 'macOS のノート PC' で記録し、
# s1-c1 に result（human の passed）と foundation（human の passed、evidence.target が product）の
# 両方が入り、daihon status --json の done-notify の foundation_pending が空かを確かめる。
set -u
root="$(pwd)"
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"
for t in daihon kantoku jq git sed; do
  command -v "${t}" >/dev/null 2>&1 || { echo "道具が無い: ${t}"; exit 77; }
done
[ -d "${root}/Daihon/examples/v2" ] || { echo "見本が無い: Daihon/examples/v2"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-realonce"
cp -R "${root}/Daihon/examples/v2" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1
jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json || exit 1
# s1-c1・s1-c2 の操作（続けて行う前の手順）
kantoku manual --root . >/dev/null 2>&1 || { echo "NG: kantoku manual が失敗した"; exit 1; }
daihon view --out page.html >/dev/null 2>&1 || { echo "NG: daihon view --out が失敗した"; exit 1; }
sed -e 's/<[^>]*>/ /g' page.html > page.txt || exit 1

daihon check done-notify s1-c1 --pass --device 'macOS のノート PC'
code=$?
[ "${code}" -eq 0 ] || { echo "NG: daihon check の終了コード ${code}"; exit 1; }

rec="$(jq '.checks["s1-c1"]' daihon/state/scenarios/done-notify.json)" || { echo "NG: jq が失敗した"; exit 1; }
echo "${rec}"
fail=0
v="$(printf '%s\n' "${rec}" | jq -r '.result.state // "なし"')"
[ "${v}" = "passed" ] || { echo "NG: result.state が passed でない（${v}）"; fail=1; }
v="$(printf '%s\n' "${rec}" | jq -r '.result.by // "なし"')"
[ "${v}" = "human" ] || { echo "NG: result.by が human でない（${v}）"; fail=1; }
v="$(printf '%s\n' "${rec}" | jq -r '.foundation.state // "なし"')"
[ "${v}" = "passed" ] || { echo "NG: foundation.state が passed でない（${v}）"; fail=1; }
v="$(printf '%s\n' "${rec}" | jq -r '.foundation.by // "なし"')"
[ "${v}" = "human" ] || { echo "NG: foundation.by が human でない（${v}）"; fail=1; }
v="$(printf '%s\n' "${rec}" | jq -r '.foundation.evidence.target // "なし"')"
[ "${v}" = "product" ] || { echo "NG: foundation.evidence.target が product でない（${v}）"; fail=1; }

st="$(daihon status --json)" || { echo "NG: daihon status --json が失敗した"; exit 1; }
fp="$(printf '%s\n' "${st}" | jq -c '[.scenarios[] | select(.id == "done-notify")] | if length == 0 then "なし" else (.[0].foundation_pending // []) end')"
echo "done-notify の foundation_pending: ${fp}"
[ "${fp}" = "[]" ] || { echo "NG: done-notify の foundation_pending が空でない（${fp}）"; fail=1; }

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
