#!/usr/bin/env bash
# daihon-check: real-check-once/s6-c3
# def-hash: sha256:f80339046bff624f12cde05e3e949b5305a063f0779b3968b0d809ea434848af
# s6-c1・s6-c2 と同じ下準備と操作（done-notify の土台の人の確認 s1-c1 を先行調査 notify-permission につなぎ、
# s1-c1 をいったん落ちたと記録する）のあと、s1-c1 を通ったと記録して、
# チェック・土台の確認・先行調査の可が 1 回の記録で入り、kantoku manual に s1-c1 も notify-permission も出ないかを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

root="${PWD}"
export PATH="${root}/.tools/bin:${root}/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

for t in daihon kantoku jq perl git sed awk grep; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "SKIP: ${t} が見つからない"
    exit 77
  fi
done
src="${root}/Daihon/examples/v2"
if [ ! -d "${src}" ]; then
  echo "SKIP: Daihon/examples/v2 が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-realonce-link"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1

# 下準備（s6-c1 と同じ）
git init -q && git add -A && git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base || { echo "NG: 下準備（git）に失敗"; exit 1; }
jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json || { echo "NG: 下準備（jq）に失敗"; exit 1; }
perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md || { echo "NG: 下準備（perl）に失敗"; exit 1; }
if ! grep -q -- '- spike: notify-permission' daihon/scenarios/done-notify.md; then
  echo "NG: 下準備で spike の補助行を入れられなかった"
  exit 1
fi
daihon validate >/dev/null 2>&1
kantoku manual --root . > manual.txt 2>&1
daihon view --out page.html >/dev/null 2>&1
sed -e 's/<[^>]*>/ /g' page.html > page.txt 2>/dev/null

# s6-c2 の操作
daihon check done-notify s1-c1 --fail --reason '許可の確認が出なかった' >/dev/null 2>&1

# このチェックの操作
out="$(daihon check done-notify s1-c1 --pass --device 'macOS のノート PC' 2>&1)"
code=$?
echo "${out}"
[ "${code}" -eq 0 ] || { echo "NG: daihon check done-notify s1-c1 --pass の終了コード ${code}"; exit 1; }

fail=0
ng() { echo "NG: $*"; fail=1; }

chk="$(jq -c '.checks["s1-c1"] | {result: .result.state, by: .result.by, foundation: .foundation.state, target: .foundation.evidence.target}' daihon/state/scenarios/done-notify.json)" || { echo "NG: done-notify.json を jq で読めない"; exit 1; }
echo "${chk}"
v="$(printf '%s\n' "${chk}" | jq -r '.result // "なし"')"
[ "${v}" = "passed" ] || ng "s1-c1 の result が passed でない（${v}）"
v="$(printf '%s\n' "${chk}" | jq -r '.by // "なし"')"
[ "${v}" = "human" ] || ng "s1-c1 の by が human でない（${v}）"
v="$(printf '%s\n' "${chk}" | jq -r '.foundation // "なし"')"
[ "${v}" = "passed" ] || ng "s1-c1 の土台の確認が passed でない（${v}）"
v="$(printf '%s\n' "${chk}" | jq -r '.target // "なし"')"
[ "${v}" = "product" ] || ng "s1-c1 の土台の確認の target が product でない（${v}）"

sp="$(jq -c '{result, by, summary: .evidence.summary, history: [.history[]?.result]}' daihon/state/spikes/notify-permission.json)" || { echo "NG: notify-permission.json を jq で読めない"; exit 1; }
echo "${sp}"
v="$(printf '%s\n' "${sp}" | jq -r '.result // "なし"')"
[ "${v}" = "go" ] || ng "先行調査の result が go でない（${v}）"
v="$(printf '%s\n' "${sp}" | jq -r '.by // "なし"')"
[ "${v}" = "human" ] || ng "先行調査の by が human でない（${v}）"
summary="$(printf '%s\n' "${sp}" | jq -r '.summary // ""')"
case "${summary}" in *done-notify*) ;; *) ng "先行調査の summary に done-notify が無い（${summary}）";; esac
case "${summary}" in *s1-c1*) ;; *) ng "先行調査の summary に s1-c1 が無い（${summary}）";; esac
v="$(printf '%s\n' "${sp}" | jq -r '.history | if length == 0 then "なし" else (.[-1] // "なし") end')"
[ "${v}" = "conditional" ] || ng "先行調査の history の最後が conditional でない（${v}）"

man="$(kantoku manual --root . 2>&1)"
code=$?
echo "${man}"
[ "${code}" -eq 0 ] || ng "kantoku manual の終了コード ${code}"
# done-notify の欄に s1-c1 が出ないこと
sec="$(printf '%s\n' "${man}" | awk '/^■ /{on=($2=="done-notify:")} on')"
if printf '%s\n' "${sec}" | grep -q 's1-c1'; then
  ng "kantoku manual の done-notify の欄に s1-c1 が出ている"
fi
if printf '%s\n' "${man}" | grep -qE 'done-notify[^[:alnum:]]+s1-c1'; then
  ng "kantoku manual に done-notify の s1-c1 が出ている"
fi
if printf '%s\n' "${man}" | grep -q 'notify-permission'; then
  ng "kantoku manual に notify-permission が出ている"
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
