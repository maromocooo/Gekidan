#!/usr/bin/env bash
# daihon-check: real-check-once/s1-c2
# def-hash: sha256:4594f6f5bc098e1e0ae60daa2ab071befb9d396d9249758258a9384b8c8b5d83
# s1-c1 と同じ準備（見本の done-notify の s1-c1 から土台確認の記録を外し、kantoku manual を出す）のあと、
# daihon view --out page.html を書き出してタグを外し、「あなたがやること」の人の確認に
# done-notify の s1-c1 のカード（見出しは見本の s1-c1 の title）が 1 枚だけ出て、
# 同じ操作が土台の確認としてもう一度出ていないかを確かめる。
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

# 見本の台本の s1-c1 の title（s1-c1 の行の次から、次のチェックの行までの補助行）
title="$(awk '
  /^- \[.*\] s1-c1: / { on=1; next }
  on && /^- / { exit }
  on && /^[[:space:]]+- title:[[:space:]]*/ { sub(/^[[:space:]]+- title:[[:space:]]*/, ""); print; exit }
' daihon/scenarios/done-notify.md)"
[ -n "${title}" ] || { echo "NG: 見本の台本の done-notify の s1-c1 に title が無い"; exit 1; }
echo "title: ${title}"

# 「あなたがやること」の欄（次の見出し「前回見たときからの変更」か「進み具合」まで）
sec="$(awk '
  /あなたがやること/ && !done { on=1 }
  on && /^[[:space:]]*(前回見たときからの変更|進み具合)[[:space:]]*$/ { on=0; done=1 }
  on { print }
' page.txt)"
[ -n "${sec}" ] || { echo "NG: page.txt に「あなたがやること」の欄が無い"; exit 1; }
printf '%s\n' "${sec}"

# カードごとに分ける。カードの頭は「人の確認」「判断」「承認」の行。
# 各行に「カード番号<TAB>見出し行なら1<TAB>行」の形で印をつける
marked="$(printf '%s\n' "${sec}" | awk '
  /^[[:space:]]*(人の確認|判断|承認)[[:space:]]/ { n++; printf "%d\t1\t%s\n", n, $0; next }
  n > 0 { printf "%d\t0\t%s\n", n, $0 }
')"

# done-notify の s1-c1 のカード: 見出しに title があるか、done-notify · s1-c1 を持つカード
cards="$(printf '%s\n' "${marked}" | awk -F '\t' -v t="${title}" '
  ($2==1 && index($3, t)) || $3 ~ /^[[:space:]]*done-notify · s1-c1([[:space:]]|$)/ { print $1 }
' | sort -u)"
ncards="$(printf '%s\n' "${cards}" | grep -c '[0-9]')"
[ "${ncards}" -eq 1 ] || { echo "NG: done-notify の s1-c1 のカードが ${ncards} 枚出ている（1 枚であるべき）"; exit 1; }
card="${cards}"

head1="$(printf '%s\n' "${marked}" | awk -F '\t' -v c="${card}" '$1==c && $2==1 { print $3; exit }')"
printf '%s\n' "${head1}" | grep -qE '^[[:space:]]*人の確認[[:space:]]' || { echo "NG: done-notify の s1-c1 のカードが人の確認のカードでない（見出し: ${head1}）"; exit 1; }
printf '%s\n' "${head1}" | grep -qF -- "${title}" || { echo "NG: カードの見出しが s1-c1 の title の文でない（見出し: ${head1}）"; exit 1; }
if printf '%s\n' "${marked}" | awk -F '\t' -v c="${card}" '$1==c { print $3 }' | grep -qE 'done-notify · s1-c1 · 土台の確認'; then
  echo "NG: done-notify の s1-c1 のカードが土台の確認のカードになっている"; exit 1
fi

# 同じ操作が土台の確認としてもう一度出ていないか
key='通知を許可していない状態で'
nkey="$(printf '%s\n' "${marked}" | awk -F '\t' -v k="${key}" 'index($3, k) { print $1 }' | sort -u | grep -c '[0-9]')"
[ "${nkey}" -le 1 ] || { echo "NG: 「${key}…」の操作が ${nkey} 枚のカードに出ている"; exit 1; }
if printf '%s\n' "${sec}" | grep -q 'done-notify · s1-c1 · 土台の確認'; then
  echo "NG: done-notify の s1-c1 が土台の確認としても出ている"; exit 1
fi
if printf '%s\n' "${sec}" | grep -q '「長い作業が終わったら、デスクトップの通知で知る」の土台を実機で確かめる'; then
  echo "NG: done-notify の土台の確認のカードが出ている"; exit 1
fi
if printf '%s\n' "${sec}" | grep -qE 'daihon check done-notify s1-c1 [^&]*--foundation'; then
  echo "NG: done-notify の s1-c1 の土台確認の記録コマンドが出ている"; exit 1
fi
echo "OK"
exit 0
