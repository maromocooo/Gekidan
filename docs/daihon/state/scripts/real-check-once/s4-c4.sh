#!/usr/bin/env bash
# daihon-check: real-check-once/s4-c4
# def-hash: sha256:a9f61184ca5ed7caf31343f71dfbf856fa525929ad2349afd2c8bd71732ae05b
# s1-c1〜s4-c2 と同じ準備と操作（notify-permission を可に上げるところまで）のあと
# kantoku manual --root . を出し、条件つき可の先行調査の欄に notify-permission が出ないかを確かめる。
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
# s1-c1〜s4-c2 の操作（続けて行う前の手順）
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
daihon check spike notify-permission --go --reason '2 つの端末アプリで許可したあと通知が出た' >/dev/null 2>&1 \
  || { echo "NG: daihon check spike notify-permission --go が失敗した"; exit 1; }
daihon view --out page4.html >/dev/null 2>&1 || { echo "NG: daihon view --out page4.html が失敗した"; exit 1; }

# このチェックの操作
out="$(kantoku manual --root . 2>&1)"
code=$?
echo "${out}"
[ "${code}" -eq 0 ] || { echo "NG: kantoku manual の終了コード ${code}"; exit 1; }

# 欄（行頭に字下げの無い行から、次の字下げの無い行の手前まで）のうち、
# 条件つき可の先行調査の欄（「条件つき可」を含む欄）に notify-permission が出ていないか
blk="$(printf '%s\n' "${out}" | awk '
  /^[^[:space:]]/ { n++ }
  n > 0 { body[n]=body[n] $0 "\n" }
  END { for (i=1; i<=n; i++) if (index(body[i], "条件つき可") > 0 && index(body[i], "notify-permission") > 0) printf "%s", body[i] }
')"
if [ -n "${blk}" ]; then
  echo "NG: 条件つき可の先行調査の欄に notify-permission が出ている"
  printf '%s\n' "${blk}"
  exit 1
fi
echo "OK"
exit 0
