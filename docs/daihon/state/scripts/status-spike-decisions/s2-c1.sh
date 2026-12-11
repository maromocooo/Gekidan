#!/usr/bin/env bash
# daihon-check: status-spike-decisions/s2-c1
# def-hash: sha256:e42d500d11e38d0652da50515cbbba098e86fadf2afcf550fdac0812eb3a99c9
# 準備 P をした見本の写しを登録し、gekidan status の自分待ちの判断に先行調査が並ぶことを確かめる
set -u

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない" >&2
  exit 77
fi

ROOT="$(pwd)"

# 1. ビルド（gekidan-status の s2-c1 と同じく、置き場は自分用の .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
if [ ! -f scripts/build-gekidan.sh ]; then
  echo "NG: scripts/build-gekidan.sh が無い（入口をビルドできない）"
  exit 1
fi
build_out="$(scripts/build-gekidan.sh 2>&1; echo "exit=$?")"
build_exit="$(printf '%s\n' "${build_out}" | tail -n 1)"
if [ "${build_exit}" != "exit=0" ]; then
  printf '%s\n' "${build_out}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が ${build_exit} で終わった（exit=0 でない）"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: ${G} が実行できる形で無い"
  exit 1
fi
if [ ! -x "${ROOT}/.tools/bin/daihon" ]; then
  echo "NG: .tools/bin/daihon が無い（ビルドされていない）"
  exit 1
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
export GEKIDAN_HOME="${D}/home"

# 2. 見本の写しと準備 P
cp -R "${ROOT}/Daihon/examples/v2" "${D}/a" || { echo "NG: 見本を写せない"; exit 1; }
S="${D}/a/daihon/spikes"
ST="${D}/a/daihon/state/spikes"
sed 's/^deadline:.*/deadline: 2000-01-01/' "${S}/global-hotkey.md" > "${D}/gh.md" \
  && mv "${D}/gh.md" "${S}/global-hotkey.md" || { echo "NG: global-hotkey.md の期限を書き換えられない"; exit 1; }
grep -q '^deadline: 2000-01-01$' "${S}/global-hotkey.md" || { echo "NG: global-hotkey.md の deadline 行が見つからない"; exit 1; }
sed 's/^id: notify-permission$/id: notify-permission-b/' "${S}/notify-permission.md" > "${S}/notify-permission-b.md" \
  || { echo "NG: notify-permission-b.md を作れない"; exit 1; }
grep -q '^id: notify-permission-b$' "${S}/notify-permission-b.md" || { echo "NG: notify-permission-b.md の id 行を書き換えられない"; exit 1; }
jq '.spike="notify-permission-b" | .result="no_go" | del(.conditions) | .criteria.p1="unmet"' \
  "${ST}/notify-permission.json" > "${ST}/notify-permission-b.json" \
  || { echo "NG: notify-permission-b.json を作れない"; exit 1; }

( cd "${D}/a" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

# 3. 登録と status
"${G}" project add "${D}/a" --name app-a > "${D}/add.txt" 2>&1 \
  || { echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" "${G}" status --json > "${D}/st.json" 2> "${D}/st.err"
code=$?
echo "exit=${code}"
PATH="${ROOT}/.tools/bin:${PATH}" "${G}" status > "${D}/st.txt" 2> "${D}/st-txt.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -eq 0 ] || ng "gekidan status --json の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${D}/st.err" | tr '\n' ' ')"

J="${D}/st.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  echo "NG: st.json が JSON として読めない: $(head -c 300 "${J}" | tr '\n' ' ')"
  exit 1
fi

JQ_DEF='def txt: [ .. | strings ] | join("\n"); def W: [.projects[]? | select(.name == "app-a") | .waiting[]?];'

jq -e '[.projects[]? | select(.name == "app-a")] | length > 0' "${J}" >/dev/null \
  || ng "projects に app-a が無い"

want='["spike:global-hotkey","spike:notify-permission","spike:notify-permission-b"]'
got="$(jq -c "${JQ_DEF} [W[] | select(.kind == \"decision\" and ((.id // \"\") | tostring | startswith(\"spike:\"))) | .id] | sort" "${J}")"
if [ "${got}" != "${want}" ]; then
  ng "waiting の kind=decision・id が spike: で始まる要素が期待と違う: ${got}"
fi

check_spike() {
  sid="$1"; word="$2"
  jq -e --arg id "spike:${sid}" --arg sid "${sid}" --arg w "${word}" \
    "${JQ_DEF} [W[] | select(.kind == \"decision\" and .id == \$id and ((.summary | txt) | contains(\$w)) and ((.summary | txt) | contains(\$sid)))] | length > 0" "${J}" >/dev/null \
    || ng "spike:${sid} の summary に「${word}」と ${sid} が無い: $(jq -c --arg id "spike:${sid}" "${JQ_DEF} [W[] | select(.id == \$id) | .summary]" "${J}" | head -c 300)"
  jq -e --arg id "spike:${sid}" --arg n "sakka consult --spike ${sid}" \
    "${JQ_DEF} [W[] | select(.kind == \"decision\" and .id == \$id and ((.next | txt) | contains(\$n)))] | length > 0" "${J}" >/dev/null \
    || ng "spike:${sid} の next に「sakka consult --spike ${sid}」が無い: $(jq -c --arg id "spike:${sid}" "${JQ_DEF} [W[] | select(.id == \$id) | .next]" "${J}" | head -c 300)"
}
check_spike global-hotkey "期限切れ"
check_spike notify-permission "条件つき可"
check_spike notify-permission-b "不可"

jq -e "${JQ_DEF} [W[] | select(.kind == \"manual\" and ((.id // \"\") | tostring | contains(\"notify-permission\")))] | length == 0" "${J}" >/dev/null \
  || ng "waiting に kind=manual で id に notify-permission を含む要素がある: $(jq -c "${JQ_DEF} [W[] | select(.kind == \"manual\" and ((.id // \"\") | tostring | contains(\"notify-permission\"))) | .id]" "${J}")"

jq -e "${JQ_DEF} [W[] | select(.kind == \"manual\" and (tostring | contains(\"done-notify\")))] | length > 0" "${J}" >/dev/null \
  || ng "waiting に kind=manual で done-notify を含む要素が無い"

T="${D}/st.txt"
grep '\[判断\]' "${T}" | grep -q 'notify-permission-b' \
  || ng "st.txt に [判断] と notify-permission-b を含む行が無い"
grep -q 'sakka consult --spike notify-permission-b' "${T}" \
  || ng "st.txt に sakka consult --spike notify-permission-b が無い"

exit "${fail}"
