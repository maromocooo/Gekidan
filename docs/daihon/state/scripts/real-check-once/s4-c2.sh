#!/usr/bin/env bash
# daihon-check: real-check-once/s4-c2
# def-hash: sha256:ad7f201f2ffe09dbb32f8b5da916f31136acdf75b9dd17f630db97ee01b1d8d5
# s1-c1〜s4-c3 と同じ準備と操作のあと、daihon check spike notify-permission --go --reason '…' で可に上げ、
# 先行調査の状態が result=go・by=human・summary=根拠・history の最後が conditional になり、
# daihon view --out page4.html の「判断」に notify-permission が出ないかを確かめる。
set -u
root="$(pwd)"
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"
for t in daihon kantoku jq git sed awk grep; do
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
# s1-c1〜s4-c3 の操作（続けて行う前の手順）
kantoku manual --root . >/dev/null 2>&1 || { echo "NG: kantoku manual が失敗した"; exit 1; }
daihon view --out page.html >/dev/null 2>&1 || { echo "NG: daihon view --out が失敗した"; exit 1; }
daihon check done-notify s1-c1 --pass --device 'macOS のノート PC' >/dev/null 2>&1 || { echo "NG: daihon check done-notify s1-c1 --pass が失敗した"; exit 1; }
kantoku manual --root . >/dev/null 2>&1 || { echo "NG: kantoku manual が失敗した（2 回目）"; exit 1; }
daihon view --out page2.html >/dev/null 2>&1 || { echo "NG: daihon view --out page2.html が失敗した"; exit 1; }
daihon check spike global-hotkey --go --reason '試作で ctrl+alt+r を受け取れた' --box prototypes/global-hotkey/ >/dev/null 2>&1 \
  && daihon check hotkey-resume s2-c2 --pass --foundation --target prototypes/global-hotkey/ --device '内蔵キーボード' >/dev/null 2>&1 \
  || { echo "NG: s2-c3 の記録のコマンドが失敗した"; exit 1; }
daihon view --out page3.html >/dev/null 2>&1 || { echo "NG: daihon view --out page3.html が失敗した"; exit 1; }
kantoku manual --root . >/dev/null 2>&1 || { echo "NG: kantoku manual が失敗した（3 回目）"; exit 1; }

# このチェックの操作
reason='2 つの端末アプリで許可したあと通知が出た'
daihon check spike notify-permission --go --reason "${reason}" || { echo "NG: daihon check spike notify-permission --go が失敗した"; exit 1; }
js="$(jq '{result, by, summary: .evidence.summary, history: [.history[]?.result]}' daihon/state/spikes/notify-permission.json)" \
  || { echo "NG: jq が失敗した"; exit 1; }
printf '%s\n' "${js}"
daihon view --out page4.html >/dev/null 2>&1 || { echo "NG: daihon view --out page4.html が失敗した"; exit 1; }
sed -e 's/<[^>]*>/ /g' page4.html > page4.txt || exit 1

fail=0
r="$(printf '%s' "${js}" | jq -r '.result')"
[ "${r}" = "go" ] || { echo "NG: result が go でない（${r}）"; fail=1; }
b="$(printf '%s' "${js}" | jq -r '.by')"
[ "${b}" = "human" ] || { echo "NG: by が human でない（${b}）"; fail=1; }
s="$(printf '%s' "${js}" | jq -r '.summary')"
[ "${s}" = "${reason}" ] || { echo "NG: summary が「${reason}」でない（${s}）"; fail=1; }
h="$(printf '%s' "${js}" | jq -r '.history | last // "(空)"')"
[ "${h}" = "conditional" ] || { echo "NG: history の最後が conditional でない（${h}）"; fail=1; }

# 「判断」のカード（次のカードの種類か次の見出しまで）に notify-permission が出ないか
txt="$(sed -e 's/&#39;/'"'"'/g' -e 's/&quot;/"/g' -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&amp;/\&/g' page4.txt)"
cards="$(printf '%s\n' "${txt}" | awk '
  /^[[:space:]]*(判断|承認|人の確認|ペルソナ)[[:space:]]/ { n++; kind[n]=$1 }
  /^[[:space:]]*(前回見たときからの変更|進み具合)[[:space:]]*$/ { n++; kind[n]="end" }
  n > 0 { body[n]=body[n] $0 "\n" }
  END { for (i=1; i<=n; i++) if (kind[i]=="判断" && index(body[i], "notify-permission") > 0) printf "%s", body[i] }
')"
if [ -n "${cards}" ]; then
  echo "NG: page4.txt の「判断」に notify-permission が出ている"
  printf '%s\n' "${cards}" | grep -v '^[[:space:]]*$'
  fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
