#!/usr/bin/env bash
# daihon-check: real-check-once/s4-c3
# def-hash: sha256:e3ebe0f9c7d13c21b6cf189525e19d66cbd6cde3b35158e7a75a8c097f5a2bb0
# s1-c1〜s4-c1 と同じ準備と操作のあと kantoku manual --root . を出し、人の確認とは別の欄に
# 条件つき可の先行調査 notify-permission が、条件の文「端末アプリごとに 1 回ずつ通知の許可が要る」と
# daihon check spike notify-permission --go --reason '<根拠>' の打ち方つきで出て、
# 人の確認の件数に数えられていないかを確かめる。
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
# s1-c1〜s4-c1 の操作（続けて行う前の手順）
kantoku manual --root . >/dev/null 2>&1 || { echo "NG: kantoku manual が失敗した"; exit 1; }
daihon view --out page.html >/dev/null 2>&1 || { echo "NG: daihon view --out が失敗した"; exit 1; }
daihon check done-notify s1-c1 --pass --device 'macOS のノート PC' >/dev/null 2>&1 || { echo "NG: daihon check done-notify s1-c1 --pass が失敗した"; exit 1; }
kantoku manual --root . >/dev/null 2>&1 || { echo "NG: kantoku manual が失敗した（2 回目）"; exit 1; }
daihon view --out page2.html >/dev/null 2>&1 || { echo "NG: daihon view --out page2.html が失敗した"; exit 1; }
daihon check spike global-hotkey --go --reason '試作で ctrl+alt+r を受け取れた' --box prototypes/global-hotkey/ >/dev/null 2>&1 \
  && daihon check hotkey-resume s2-c2 --pass --foundation --target prototypes/global-hotkey/ --device '内蔵キーボード' >/dev/null 2>&1 \
  || { echo "NG: s2-c3 の記録のコマンドが失敗した"; exit 1; }
daihon view --out page3.html >/dev/null 2>&1 || { echo "NG: daihon view --out page3.html が失敗した"; exit 1; }
sed -e 's/<[^>]*>/ /g' page3.html > page3.txt || exit 1

# このチェックの操作
out="$(kantoku manual --root . 2>&1)"
code=$?
echo "${out}"
[ "${code}" -eq 0 ] || { echo "NG: kantoku manual の終了コード ${code}"; exit 1; }

# notify-permission が出る欄（行頭に字下げの無い行から、次の字下げの無い行の手前まで）
blk="$(printf '%s\n' "${out}" | awk '
  /^[^[:space:]]/ { n++ }
  n > 0 { body[n]=body[n] $0 "\n" }
  END { for (i=1; i<=n; i++) if (index(body[i], "notify-permission") > 0) printf "%s", body[i] }
')"
if [ -z "${blk}" ]; then
  echo "NG: kantoku manual に先行調査 notify-permission が出ていない"
  exit 1
fi
echo "--- notify-permission が出る欄 ---"
printf '%s\n' "${blk}"
echo "---"

fail=0
printf '%s\n' "${blk}" | grep -qF '条件つき可' || { echo "NG: notify-permission が条件つき可として出ていない"; fail=1; }
printf '%s\n' "${blk}" | grep -qF '端末アプリごとに 1 回ずつ通知の許可が要る' \
  || { echo "NG: 条件の文「端末アプリごとに 1 回ずつ通知の許可が要る」が無い"; fail=1; }
printf '%s\n' "${blk}" | grep -qE "daihon check spike notify-permission --go --reason +[^[:space:]]" \
  || { echo "NG: daihon check spike notify-permission --go --reason '<根拠>' の打ち方が無い"; fail=1; }
# 人の確認とは別の欄か（その欄に人の確認の項目が入っていない）
if printf '%s\n' "${blk}" | grep -qE '^[[:space:]]*- s[0-9]+-c[0-9]+ '; then
  echo "NG: notify-permission が人の確認の項目と同じ欄に出ている（別の欄であるべき）"; fail=1
fi

# 人の確認の件数に数えられていないか: 見出しの件数と人の確認の項目の数が同じ
head_n="$(printf '%s\n' "${out}" | grep -m1 -F '人の確認' | grep -oE '[0-9]+ 件' | head -n 1 | tr -cd '0-9')"
items_n="$(printf '%s\n' "${out}" | grep -cE '^[[:space:]]*- s[0-9]+-c[0-9]+ ')"
if [ -z "${head_n}" ]; then
  echo "NG: 人の確認の件数の見出しが読めない"; fail=1
elif [ "${head_n}" -ne "${items_n}" ]; then
  echo "NG: 人の確認の件数が ${head_n} 件で、人の確認の項目（${items_n} 件）と合わない（先行調査が数えられている）"; fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
