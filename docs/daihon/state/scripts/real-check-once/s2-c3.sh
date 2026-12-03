#!/usr/bin/env bash
# daihon-check: real-check-once/s2-c3
# def-hash: sha256:18411f09e1982a169faad1f3a7a71b5b4acce71358e63e95aa775514af3a27e9
# s1-c1〜s2-c2 と同じ準備と操作（見本の done-notify の s1-c1 から土台確認の記録を外し、
# daihon check done-notify s1-c1 --pass で記録する）のあと、先行調査 global-hotkey を可にして
# hotkey-resume の s2-c2 を土台確認（--foundation --target prototypes/global-hotkey/）として記録し、
# s2-c2 には foundation（target: prototypes/global-hotkey/）だけが入り、result が無いかを確かめる。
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
# s1-c1〜s2-c2 の操作（続けて行う前の手順）
kantoku manual --root . >/dev/null 2>&1 || { echo "NG: kantoku manual が失敗した"; exit 1; }
daihon view --out page.html >/dev/null 2>&1 || { echo "NG: daihon view --out が失敗した"; exit 1; }
sed -e 's/<[^>]*>/ /g' page.html > page.txt || exit 1
daihon check done-notify s1-c1 --pass --device 'macOS のノート PC' >/dev/null 2>&1 || { echo "NG: daihon check done-notify s1-c1 --pass が失敗した"; exit 1; }
kantoku manual --root . >/dev/null 2>&1 || { echo "NG: kantoku manual が失敗した（2 回目）"; exit 1; }
daihon view --out page2.html >/dev/null 2>&1 || { echo "NG: daihon view --out page2.html が失敗した"; exit 1; }
sed -e 's/<[^>]*>/ /g' page2.html > page2.txt || exit 1

# このチェックの操作
daihon check spike global-hotkey --go --reason '試作で ctrl+alt+r を受け取れた' --box prototypes/global-hotkey/ \
  && daihon check hotkey-resume s2-c2 --pass --foundation --target prototypes/global-hotkey/ --device '内蔵キーボード'
code=$?
[ "${code}" -eq 0 ] || { echo "NG: 記録のコマンドの終了コード ${code}"; exit 1; }

f="daihon/state/scenarios/hotkey-resume.json"
[ -f "${f}" ] || { echo "NG: ${f} が無い"; exit 1; }
c="$(jq '.checks["s2-c2"]' "${f}")" || { echo "NG: jq が失敗した"; exit 1; }
echo "${c}"

fail=0
printf '%s\n' "${c}" | jq -e '.foundation != null' >/dev/null 2>&1 || { echo "NG: s2-c2 に foundation が無い"; fail=1; }
target="$(printf '%s\n' "${c}" | jq -r '.foundation.evidence.target // .foundation.target // empty' 2>/dev/null)"
[ "${target}" = "prototypes/global-hotkey/" ] || { echo "NG: foundation の target が prototypes/global-hotkey/ でない（${target}）"; fail=1; }
if printf '%s\n' "${c}" | jq -e 'has("result") and .result != null' >/dev/null 2>&1; then
  echo "NG: s2-c2 に result が入っている（チェックが通ったになっている）"; fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
