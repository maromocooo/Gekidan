#!/usr/bin/env bash
# daihon-check: real-check-once/s6-c1
# def-hash: sha256:adff2b9954d80a1d6ba3ce1c49fc67263a37bc2d6e8ffb005dff29544fb4ab23
# done-notify の土台の人の確認 s1-c1 を条件つき可の先行調査 notify-permission につないでから、
# daihon validate・kantoku manual・daihon view --out の出力を確かめる。
set -u

root="${PWD}"
export PATH="${root}/.tools/bin:${root}/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

for t in daihon kantoku jq perl git sed awk; do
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

git init -q && git add -A && git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base || { echo "NG: 下準備（git）に失敗"; exit 1; }
jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json || { echo "NG: 下準備（jq）に失敗"; exit 1; }
perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md || { echo "NG: 下準備（perl）に失敗"; exit 1; }
if ! grep -q -- '- spike: notify-permission' daihon/scenarios/done-notify.md; then
  echo "NG: 下準備で spike の補助行を入れられなかった"
  exit 1
fi

fail=0
ng() { echo "NG: $*"; fail=1; }

question='macOS で、端末から起動した CLI がデスクトップ通知を出し、初回の許可のあとも確実に表示されるか？'

# 1. daihon validate: エラー 0 件・警告 2 件
vout="$(daihon validate 2>&1)"
vcode=$?
echo "${vout}"
if [ "${vcode}" -ne 0 ]; then
  ng "daihon validate の終了コードが ${vcode}（0 であるべき）"
fi
if ! printf '%s\n' "${vout}" | grep -q 'エラー 0 件'; then
  ng "daihon validate がエラー 0 件でない"
fi
if ! printf '%s\n' "${vout}" | grep -q '警告 2 件'; then
  ng "daihon validate が警告 2 件でない"
fi

# 2. kantoku manual
kantoku manual --root . > manual.txt 2>&1 || ng "kantoku manual が失敗した"
daihon view --out page.html >/dev/null 2>&1 || ng "daihon view --out が失敗した"
sed -e 's/<[^>]*>/ /g' page.html > page.txt 2>/dev/null

# manual.txt: done-notify の s1-c1 の記録の打ち方が 1 回だけ（土台確認と人の確認の 2 つに分かれない）
n_pass="$(grep -c 'daihon check done-notify s1-c1 --pass' manual.txt)"
if [ "${n_pass}" -ne 1 ]; then
  ng "manual.txt に done-notify の s1-c1 が ${n_pass} 回載っている（1 回であるべき）"
fi

# manual.txt: done-notify の欄の s1-c1 の項目（次の項目・次の見出しまで）
awk '
  /^■/ { inblk = ($0 ~ /done-notify/); incard = 0; next }
  /^[^[:space:]]/ { inblk = 0; incard = 0; next }
  inblk && /^[[:space:]]*- s[0-9]+-c[0-9]+/ { incard = ($0 ~ /- s1-c1([^0-9]|$)/) ; if (incard) print; next }
  inblk && incard { print }
' manual.txt > manual-card.txt
awk '
  /^■/ { inblk = ($0 ~ /done-notify/); incard = 0; print "·OUT·"; next }
  /^[^[:space:]]/ { inblk = 0; incard = 0; print; next }
  inblk && /^[[:space:]]*- s[0-9]+-c[0-9]+/ { incard = ($0 ~ /- s1-c1([^0-9]|$)/); if (!incard) print; next }
  inblk && incard { next }
  { print }
' manual.txt > manual-rest.txt
if [ ! -s manual-card.txt ]; then
  ng "manual.txt の done-notify の欄に s1-c1 の項目が無い"
fi
grep -q 'この 1 回で済むもの' manual-card.txt || ng "manual.txt の s1-c1 の項目に「この 1 回で済むもの」が無い"
grep -q '土台' manual-card.txt || ng "manual.txt の s1-c1 の項目に土台の確認が添えられていない"
grep -qF "${question}" manual-card.txt || ng "manual.txt の s1-c1 の項目に先行調査の問いが添えられていない"
# 条件つき可の先行調査の欄（s1-c1 の項目の外）に notify-permission が出ない
if grep -q 'notify-permission' manual-rest.txt; then
  ng "manual.txt の s1-c1 の項目の外（条件つき可の先行調査の欄）に notify-permission が出ている"
  grep -n 'notify-permission' manual-rest.txt
fi

# 3. page.txt: 「あなたがやること」の項目（判断・承認・人の確認…）に分ける
awk '
  /あなたがやること/ { intodo = 1; next }
  intodo && /^前回見たときからの変更/ { intodo = 0 }
  intodo && /^  [^ ]+  / { n++ }
  intodo && n > 0 { print n "\t" $0 }
' page.txt > page-todo.txt
if [ ! -s page-todo.txt ]; then
  ng "page.txt に「あなたがやること」の項目が無い"
fi
n_card="$(grep -c 'done-notify · s1-c1' page-todo.txt)"
if [ "${n_card}" -ne 1 ]; then
  ng "page.txt の「あなたがやること」に done-notify の s1-c1 が ${n_card} 回載っている（1 回であるべき）"
fi
card_no="$(awk -F '\t' '/done-notify · s1-c1/ { print $1; exit }' page-todo.txt)"
if [ -n "${card_no}" ]; then
  awk -F '\t' -v k="${card_no}" '$1 == k' page-todo.txt > page-card.txt
  head -n 1 page-card.txt | grep -q '人の確認' || ng "page.txt の done-notify の s1-c1 が人の確認として載っていない"
  grep -q 'この 1 回で済むもの' page-card.txt || ng "page.txt の s1-c1 のカードに「この 1 回で済むもの」が無い"
  grep -q '土台' page-card.txt || ng "page.txt の s1-c1 のカードに土台の確認が添えられていない"
  grep -qF "${question}" page-card.txt || ng "page.txt の s1-c1 のカードに先行調査の問いが添えられていない"
fi
# 「判断」のカードに notify-permission が出ない
awk -F '\t' '
  $1 != cur { cur = $1; isdec = ($2 ~ /^  判断  /) }
  isdec { print $2 }
' page-todo.txt > page-decide.txt
if grep -q 'notify-permission' page-decide.txt; then
  ng "page.txt の「判断」に notify-permission が出ている"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- manual.txt ---"
  cat manual.txt
  exit 1
fi
echo "OK"
exit 0
