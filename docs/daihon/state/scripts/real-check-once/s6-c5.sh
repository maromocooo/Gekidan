#!/usr/bin/env bash
# daihon-check: real-check-once/s6-c5
# def-hash: sha256:31034de98fa0f3a0c65770320a009e4b4a07ab4e0c8e29800055c3847cfeca97
# done-notify の s1-c1 を通してから、あとで先行調査 notify-permission につないだとき、
# 先行調査は条件つき可のまま、ページの「あなたがやること」と kantoku manual に可に上げる打ち方が 1 回だけ出る。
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
w="${d}/try-realonce-done"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1

git init -q && git add -A && git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base || { echo "NG: 下準備（git）に失敗"; exit 1; }
daihon check done-notify s1-c1 --pass || { echo "NG: daihon check done-notify s1-c1 --pass が失敗"; exit 1; }
perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md || { echo "NG: 下準備（perl）に失敗"; exit 1; }
if ! grep -q -- '- spike: notify-permission' daihon/scenarios/done-notify.md; then
  echo "NG: 下準備で spike の補助行を入れられなかった"
  exit 1
fi
kantoku manual --root . > manual.txt || { echo "NG: kantoku manual が失敗"; exit 1; }
daihon view --out page.html >/dev/null || { echo "NG: daihon view --out が失敗"; exit 1; }
sed -e 's/<[^>]*>/ /g' page.html > page.txt
# 表示用の文字の置き換え（&#39; など）を戻した写し
sed -e "s/&#39;/'/g" -e 's/&quot;/"/g' -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&amp;/\&/g' page.txt > page-dec.txt

fail=0
ng() { echo "NG: $*"; fail=1; }

# 1. 先行調査は条件つき可のまま
res="$(jq -r .result daihon/state/spikes/notify-permission.json 2>&1)"
if [ "${res}" != "conditional" ]; then
  ng "notify-permission の result が ${res}（conditional のままであるべき）"
fi

# 打ち方の行・すでに確かめたことの行を確かめる
# $1 = 見る範囲のファイル, $2 = 名前
check_area() {
  f="$1"; name="$2"
  n_cmd="$(grep -c 'daihon check spike notify-permission --go --reason' "${f}")"
  if [ "${n_cmd}" -ne 1 ]; then
    ng "${name} に daihon check spike notify-permission --go --reason の打ち方が ${n_cmd} 回出ている（1 回であるべき）"
  fi
  cmd_line="$(grep 'daihon check spike notify-permission --go --reason' "${f}" | head -n 1)"
  if [ -n "${cmd_line}" ]; then
    reason="${cmd_line#*--reason}"
    printf '%s\n' "${reason}" | grep -q 'done-notify' || ng "${name} の打ち方の根拠に done-notify が無い"
    printf '%s\n' "${reason}" | grep -q 's1-c1' || ng "${name} の打ち方の根拠に s1-c1 が無い"
  fi
  # notify-permission の残りの条件は done-notify の s1-c1 でもう確かめた、という説明
  if ! grep -v 'daihon check spike notify-permission --go' "${f}" | grep 's1-c1' | grep -Eq '確かめ|通っ|通過|済'; then
    ng "${name} に、notify-permission の残りの条件は done-notify の s1-c1 でもう確かめたことが出ていない"
  fi
  grep -q 'notify-permission' "${f}" || ng "${name} に notify-permission が出ていない"
}

# 2. manual.txt
check_area manual.txt "manual.txt"

# 3. page.txt の「あなたがやること」
awk '
  /あなたがやること/ { intodo = 1; next }
  intodo && /前回見たときからの変更/ { intodo = 0 }
  intodo { print }
' page-dec.txt > page-todo.txt
if [ ! -s page-todo.txt ]; then
  ng "page.txt に「あなたがやること」が無い"
else
  check_area page-todo.txt "page.txt の「あなたがやること」"
fi

# 4. page.txt の「判断」に sakka consult --spike notify-permission が出ない
awk '
  /^  [^ ]+  / { isdec = ($0 ~ /^  判断  /) }
  isdec { print }
' page-todo.txt > page-decide.txt
if grep -q 'sakka consult --spike notify-permission' page-decide.txt; then
  ng "page.txt の「判断」に sakka consult --spike notify-permission が出ている"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- manual.txt ---"
  cat manual.txt
  echo "--- page.txt の「あなたがやること」 ---"
  grep -v '^[[:space:]]*$' page-todo.txt
  exit 1
fi
echo "OK"
exit 0
