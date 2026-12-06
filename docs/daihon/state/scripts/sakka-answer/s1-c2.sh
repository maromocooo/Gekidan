#!/usr/bin/env bash
# daihon-check: sakka-answer/s1-c2
# def-hash: sha256:b111fb0d649acf460584a9a9508fc9d03052d92c1b777e0f133a9736bb863911
# s1-c1 の手順のあとに続けて、残った 2 つの質問に本人として答えると、質問が残らず、問答の記録に答えが残ることを確かめる（代役のエージェントを使う）

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、目印の無いシェルが要るこのチェックは実行できない"
  exit 77
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: ${ROOT}/.tools/bin/sakka が無い"
  exit 1
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

# --- s1-c1 の手順（sakka-in-agent の s1-c1 と同じ準備） ---
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}/app" || { echo "NG: 写しに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

cat > "${W}/brief.md" <<'EOF'
## やってほしいこと
目印の依頼: rename-7d3
EOF

Q1T='名前に使える文字を絞りますか？'
Q2T='一覧に古い名前も出しますか？'
Q3T='タグの色を選べるようにしますか？'
ANS='名前は 40 文字までにする'
ANS2='それで進めてください'

cat > "${W}/agent.sh" <<EOF
cp "\${SAKKA_PROMPT_FILE}" "${W}/prompt.txt"
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
cat <<'OUT'
足しました。

\`\`\`sakka-questions
[
  {"question": "${Q1T}", "recommend": "絞らない", "reason": "まずは自由に付けられるほうが手間が少ない"},
  {"question": "${Q2T}", "recommend": "出さない", "reason": "一覧が長くなるのを避けたい"}
]
\`\`\`
OUT
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out1.json" 2> "${W}/err1.txt"
code1=$?
if [ "${code1}" -ne 0 ]; then
  echo "NG: 準備の sakka brief の終了コードが 0 でない（exit=${code1}）: $(head -c 300 "${W}/err1.txt" | tr '\n' ' ')"
  exit 1
fi
S="$(jq -r '.session // empty' "${W}/out1.json" 2>/dev/null)"
Q1="$(jq -r '.questions[0].id // empty' "${W}/out1.json" 2>/dev/null)"
Q2="$(jq -r '.questions[1].id // empty' "${W}/out1.json" 2>/dev/null)"
if [ -z "${S}" ] || [ -z "${Q1}" ] || [ -z "${Q2}" ]; then
  echo "NG: 準備の out1.json から .session・.questions[0].id・.questions[1].id を取れない"
  exit 1
fi

cat > "${W}/agent2.sh" <<EOF
cp "\${SAKKA_PROMPT_FILE}" "${W}/prompt2.txt"
echo called >> "${W}/calls2"
awk '{ print } /^### セッション\$/ { print "- \`session-tag\` [P3] @solo-dev: セッションにタグを付けて探す" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
cat <<'OUT'
足しました。

\`\`\`sakka-questions
[
  {"question": "${Q3T}", "recommend": "選べない", "reason": "まずは 1 色で足りる"}
]
\`\`\`
OUT
EOF

jq -n --arg id "${Q1}" --arg text "${ANS}" \
  '{answers: [{id: $id, answer: "other", text: $text, by: "proxy"}]}' > "${W}/answers.json" \
  || { echo "NG: 答えのファイルを作れない"; exit 1; }

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent2.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka answer "${W}/answers.json" --session "${S}" --json --root . > "${W}/out2.json" 2> "${W}/err2.txt"
code2=$?
if [ "${code2}" -ne 0 ]; then
  echo "NG: s1-c1 の手順の sakka answer の終了コードが 0 でない（exit=${code2}）: $(head -c 300 "${W}/err2.txt" | tr '\n' ' ')"
  exit 1
fi

# --- s1-c2: out2.json に残っている質問の両方に本人として答える ---
if ! jq -e '(.questions | type) == "array" and (.questions | length) == 2' "${W}/out2.json" >/dev/null 2>&1; then
  echo "NG: s1-c1 の手順の out2.json に、残っている質問が 2 つ無い"
  exit 1
fi
jq --arg text "${ANS2}" '{answers: [.questions[] | {id: .id, answer: "yes", text: $text, by: "owner"}]}' "${W}/out2.json" > "${W}/answers2.json" \
  || { echo "NG: 答えのファイル answers2.json を作れない"; exit 1; }

cat > "${W}/agent3.sh" <<EOF
cp "\${SAKKA_PROMPT_FILE}" "${W}/prompt3.txt"
echo "続きを書きました。"
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent3.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka answer "${W}/answers2.json" --session "${S}" --json --root . > "${W}/out3.json" 2> "${W}/err3.txt"
code3=$?
echo "exit=${code3}"
PATH="${ROOT}/.tools/bin:${PATH}" sakka sessions --json --root . > "${W}/sessions.json" 2> "${W}/err4.txt"
code4=$?
echo "sessions exit=${code4}"

fail=0
ng() { echo "NG: $1"; fail=1; }

SD=""
if ! jq -e . "${W}/out3.json" >/dev/null 2>&1; then
  ng "out3.json が JSON として読めない（sakka answer の exit=${code3}）: $(head -c 300 "${W}/err3.txt" | tr '\n' ' ')"
else
  J="${W}/out3.json"
  jq -e '(.questions | type) == "array" and (.questions | length) == 0' "${J}" >/dev/null \
    || ng "out3.json の .questions が空の配列でない"
  jq -e '.ok == true' "${J}" >/dev/null || ng "out3.json の .ok が true でない"
  SD="$(jq -r '.session_dir // empty' "${J}")"
fi

if ! jq -e . "${W}/sessions.json" >/dev/null 2>&1; then
  ng "sakka sessions --json の出力が JSON として読めない（exit=${code4}）: $(head -c 300 "${W}/err4.txt" | tr '\n' ' ')"
else
  jq -e --arg s "${S}" '[.sessions[]? | select(.session == $s)] | length >= 1' "${W}/sessions.json" >/dev/null \
    || ng "sakka sessions --json に、session が S（${S}）の要素が無い"
  jq -e --arg s "${S}" '[.sessions[]? | select(.session == $s)] | all(((.questions | type) == "array") and ((.questions | length) == 0))' "${W}/sessions.json" >/dev/null \
    || ng "sakka sessions --json の、session が S（${S}）の要素の questions が空の配列でない"
fi

P="${W}/prompt3.txt"
if [ ! -f "${P}" ]; then
  ng "prompt3.txt ができていない（代役が起動していないか SAKKA_PROMPT_FILE が無い）"
elif grep -F "${ANS2}" "${P}" | grep -qF '代理'; then
  ng "prompt3.txt の「${ANS2}」を含む行に「代理」がある"
fi

if [ -z "${SD}" ]; then
  ng "out3.json の .session_dir が取れない"
else
  case "${SD}" in
    /*) SDP="${SD}" ;;
    *) SDP="${W}/app/${SD}" ;;
  esac
  if [ ! -d "${SDP}" ]; then
    ng ".session_dir（${SD}）のフォルダが無い"
  else
    grep -rqF "${ANS}" "${SDP}" || ng ".session_dir の下のファイルに「${ANS}」が無い"
    grep -rqF "${ANS2}" "${SDP}" || ng ".session_dir の下のファイルに「${ANS2}」が無い"
  fi
fi

exit "${fail}"
