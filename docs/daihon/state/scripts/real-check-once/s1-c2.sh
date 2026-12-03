#!/usr/bin/env bash
# daihon-check: real-check-once/s1-c2
# def-hash: sha256:a34cf65ed04c25a1e9a30315098f5cecb14b6f106cab2a44e4c4b8ec4fbf5232
# s1-c1 と同じ準備（見本の done-notify の s1-c1 から土台確認の記録を外し、kantoku manual を出す）のあと、
# daihon view --out page.html を書き出してタグを外し、「あなたがやること」に
# done-notify の「通知を許可していない状態で」の確認が人の確認として 1 回だけ出て、
# 土台の確認としてもう一度出ていないかを確かめる。
set -u
root="$(pwd)"
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"
for t in daihon kantoku jq git sed awk; do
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
kantoku manual --root . >/dev/null 2>&1 || { echo "NG: kantoku manual が失敗した"; exit 1; }

daihon view --out page.html || { echo "NG: daihon view --out が失敗した"; exit 1; }
sed -e 's/<[^>]*>/ /g' page.html > page.txt || exit 1

# 「あなたがやること」の欄（次の見出し「前回見たときからの変更」か「進み具合」まで）を取り出す
sec="$(awk '
  /あなたがやること/ && !done { on=1 }
  on && /^[[:space:]]*(前回見たときからの変更|進み具合)[[:space:]]*$/ { on=0; done=1 }
  on { print }
' page.txt)"
[ -n "${sec}" ] || { echo "NG: page.txt に「あなたがやること」の欄が無い"; exit 1; }
printf '%s\n' "${sec}"

key='通知を許可していない状態で'
n="$(printf '%s\n' "${sec}" | grep -c "${key}")"
[ "${n}" -eq 1 ] || { echo "NG: 「${key}」の確認が ${n} 回出ている（1 回であるべき）"; exit 1; }

# その確認が人の確認のカード（done-notify · s1-c1）に入っているか
card="$(printf '%s\n' "${sec}" | awk -v k="${key}" '
  /^[[:space:]]*(人の確認|判断|承認)[[:space:]]/ { buf="" }
  { buf = buf $0 "\n" }
  index($0, k) { printf "%s", buf; exit }
')"
printf '%s\n' "${card}" | grep -qE '^[[:space:]]*人の確認[[:space:]]' || { echo "NG: 「${key}」の確認が人の確認のカードに入っていない"; exit 1; }
printf '%s\n' "${card}" | grep -q 'done-notify · s1-c1' || { echo "NG: 「${key}」の確認が done-notify の s1-c1 のカードでない"; exit 1; }
printf '%s\n' "${card}" | grep -qE "すること：[[:space:]]*${key}" || { echo "NG: 確認が「${key}」で始まっていない"; exit 1; }

# 同じ操作が土台の確認としてもう一度出ていないか
if printf '%s\n' "${sec}" | grep -q 'done-notify · s1-c1 · 土台の確認'; then
  echo "NG: done-notify の s1-c1 が土台の確認としても出ている"; exit 1
fi
if printf '%s\n' "${sec}" | grep -q '「長い作業が終わったら、デスクトップの通知で知る」の土台を実機で確かめる'; then
  echo "NG: done-notify の土台の確認のカードが出ている"; exit 1
fi
if printf '%s\n' "${sec}" | grep -qE 'daihon check done-notify s1-c1 --foundation'; then
  echo "NG: done-notify の s1-c1 の土台確認の記録コマンドが出ている"; exit 1
fi
echo "OK"
exit 0
