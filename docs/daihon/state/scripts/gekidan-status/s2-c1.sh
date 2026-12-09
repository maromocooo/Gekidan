#!/usr/bin/env bash
# daihon-check: gekidan-status/s2-c1
# def-hash: sha256:0a01f8ac180463f7f26b5f32d0443f609ce07089743c2d29052bf06531d71681
# gekidan status --json に、進み・自分待ち（承認・人の確認・判断・質問）・頼んだ差分・ページが出ることを確かめる。
set -u

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、目印の無いシェルが要るこのチェックは実行できない"
  exit 77
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからないので確かめられない"
  exit 77
fi

ROOT="$(pwd)"

# 1. ビルド（s1-c1 と同じく、置き場は自分用の .tmp/gekidan-target）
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
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: .tools/bin/sakka が無い"
  exit 1
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
export GEKIDAN_HOME="${D}/home"

# 2. 見本の写しと詰まりの発見
cp -R "${ROOT}/Daihon/examples/v2" "${D}/a" || { echo "NG: 見本を写せない"; exit 1; }
mkdir -p "${D}/a/daihon/state/findings"
cat > "${D}/a/daihon/state/findings/f-20261206-session-start-stuck-1.json" <<'EOF'
{"daihon":2,"id":"f-20261206-session-start-stuck-1","at":"2026-12-06T10:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"見本の詰まり"}
EOF
( cd "${D}/a" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

# 3. sakka-in-agent の s1-c1 と同じ依頼のファイルと代役で sakka brief を 1 回
cat > "${D}/brief.md" <<'EOF'
## やってほしいこと
目印の依頼: rename-7d3
EOF

Q1='名前に使える文字を絞りますか？'
Q2='一覧に古い名前も出しますか？'
R1='絞らない'
R2='出さない'
E1='まずは自由に付けられるほうが手間が少ない'
E2='一覧が長くなるのを避けたい'

cat > "${D}/agent.sh" <<EOF
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
cat <<'OUT'
足しました。

\`\`\`sakka-questions
[
  {"question": "${Q1}", "recommend": "${R1}", "reason": "${E1}"},
  {"question": "${Q2}", "recommend": "${R2}", "reason": "${E2}"}
]
\`\`\`
OUT
EOF

( cd "${D}/a" && SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" \
    sakka brief "${D}/brief.md" --json --root . > "${D}/brief.json" 2> "${D}/brief.err" )
bcode=$?
if [ "${bcode}" -ne 0 ]; then
  echo "NG: 準備の sakka brief が exit=${bcode} で終わった: $(head -c 300 "${D}/brief.err" | tr '\n' ' ')"
  exit 1
fi
# sakka brief の返した問答の id（session）
QID="$(jq -r '.session // empty | strings' "${D}/brief.json" 2>/dev/null)"
if [ -z "${QID}" ]; then
  echo "NG: 準備の sakka brief の出力から問答の id（session）が取れない: $(head -c 300 "${D}/brief.json" | tr '\n' ' ')"
  exit 1
fi

# 4. 登録と status --json
"${G}" project add "${D}/a" --name app-a > "${D}/add.txt" 2>&1 \
  || { echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" "${G}" status --json > "${D}/st.json" 2> "${D}/st.err"
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -eq 0 ] || ng "gekidan status --json の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${D}/st.err" | tr '\n' ' ')"

if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(head -c 300 "${D}/st.json" | tr '\n' ' ')"
  exit 1
fi

J="${D}/st.json"
# 文字列でも配列でも、中の文字列をつないで 1 つにする
JQ_DEF='def txt: [ .. | strings ] | join("\n");'

jq -e '(.projects | type) == "array" and (.projects | length) == 1' "${J}" >/dev/null \
  || ng ".projects が 1 個でない"
jq -e '.projects[0].name == "app-a"' "${J}" >/dev/null \
  || ng ".projects[0].name が app-a でない"

P='.projects[0]'

jq -e "${JQ_DEF} [${P}.waiting[]? | select(.kind == \"approval\" and .id == \"two-machine-dev\" and ((.next | txt) | contains(\"daihon approve persona two-machine-dev\")))] | length > 0" "${J}" >/dev/null \
  || ng "waiting に kind=approval・id=two-machine-dev・next に「daihon approve persona two-machine-dev」の要素が無い"

jq -e "${JQ_DEF} [${P}.waiting[]? | select(.kind == \"manual\" and (tostring | contains(\"done-notify\")) and ((.next | txt) | length > 0))] | length > 0" "${J}" >/dev/null \
  || ng "waiting に kind=manual で done-notify を含み next が空でない要素が無い"

jq -e "${JQ_DEF} [${P}.waiting[]? | select(.kind == \"decision\" and .id == \"f-20261206-session-start-stuck-1\" and ((.next | txt) | contains(\"sakka consult --finding f-20261206-session-start-stuck-1\")))] | length > 0" "${J}" >/dev/null \
  || ng "waiting に kind=decision・id=f-20261206-session-start-stuck-1・next に「sakka consult --finding f-20261206-session-start-stuck-1」の要素が無い"

jq -e --arg q "${Q1}" --arg id "${QID}" "${JQ_DEF} [${P}.waiting[]? | select(.kind == \"question\" and ((.summary | txt) | contains(\$q)) and ((.next | txt) | contains(\"sakka answer\")) and ((.next | txt) | contains(\$id)))] | length > 0" "${J}" >/dev/null \
  || ng "waiting に kind=question・summary に問い・next に sakka answer と問答の id（${QID}）の要素が無い"

jq -e "[${P}.changes[]? | strings | select(startswith(\"+ session-rename\"))] | length > 0" "${J}" >/dev/null \
  || ng "changes に「+ session-rename」で始まる要素が無い"

jq -e "[${P}.progress | .. | objects | select(.failed? == 1)] | length > 0" "${J}" >/dev/null \
  || ng "progress にシナリオの状態ごとの数（failed が 1）が無い"
jq -e "[${P}.progress | .. | arrays] | length > 0" "${J}" >/dev/null \
  || ng "progress に修正ループの順番待ちの配列が無い"

jq -e "${JQ_DEF} (${P}.page | txt) | contains(\"daihon view\")" "${J}" >/dev/null \
  || ng "page に daihon view が無い"

jq -e "(${P}.error == null) or (${P}.error == \"\")" "${J}" >/dev/null \
  || ng "error が空でも null でもない: $(jq -c "${P}.error" "${J}" | head -c 200)"

exit "${fail}"
