#!/usr/bin/env bash
# daihon-check: sakka-answer/s1-c1
# def-hash: sha256:7a6267420316316e70975a7c1ff720d29bf426d0059a24a4a388bce8e89ca700
# sakka brief で質問を受け取り、sakka answer で 1 つに答えると、続きが書かれ、残りの質問と新しい質問が返ることを確かめる（代役のエージェントを使う）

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

# --- sakka-in-agent の s1-c1 と同じ準備 ---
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

cat > "${W}/agent.sh" <<EOF
cp "\${SAKKA_PROMPT_FILE}" "${W}/prompt.txt"
printf '%s\n' "\${DAIHON_AGENT:-}" > "${W}/mark.txt"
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
if ! jq -e . "${W}/out1.json" >/dev/null 2>&1; then
  echo "NG: 準備の out1.json が JSON として読めない"
  exit 1
fi
S="$(jq -r '.session // empty' "${W}/out1.json")"
Q1="$(jq -r '.questions[0].id // empty' "${W}/out1.json")"
Q2="$(jq -r '.questions[1].id // empty' "${W}/out1.json")"
if [ -z "${S}" ] || [ -z "${Q1}" ] || [ -z "${Q2}" ]; then
  echo "NG: 準備の out1.json から .session・.questions[0].id・.questions[1].id を取れない"
  exit 1
fi

# --- 代役を替える ---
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
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ "${code}" -ne 0 ]; then
  ng "sakka answer の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${W}/err2.txt" | tr '\n' ' ')"
fi

if [ ! -f "${W}/calls2" ]; then
  ng "calls2 ができていない（代役が起動していない）"
else
  n="$(wc -l < "${W}/calls2" | tr -d ' ')"
  [ "${n}" = "1" ] || ng "calls2 が 1 行でない（${n} 行）"
fi

if ! jq -e . "${W}/out2.json" >/dev/null 2>&1; then
  ng "out2.json が JSON として読めない"
else
  J="${W}/out2.json"
  jq -e '.ok == true' "${J}" >/dev/null || ng ".ok が true でない"
  jq -e '[.changes[]? | strings | select(startswith("+ session-tag"))] | length > 0' "${J}" >/dev/null \
    || ng ".changes に「+ session-tag」で始まる要素が無い"
  jq -e '(.questions | type) == "array" and (.questions | length) == 2' "${J}" >/dev/null \
    || ng ".questions が 2 個でない"
  jq -e --arg id "${Q2}" --arg q "${Q2T}" '[.questions[]? | select(.id == $id and .question == $q)] | length >= 1' "${J}" >/dev/null \
    || ng ".questions に、id が Q2（${Q2}）で問いが「${Q2T}」の要素が無い"
  jq -e --arg q1 "${Q1}" --arg q2 "${Q2}" --arg q "${Q3T}" \
    '[.questions[]? | select(.question == $q and .id != $q1 and .id != $q2)] | length >= 1' "${J}" >/dev/null \
    || ng ".questions に、問いが「${Q3T}」で id が Q1 とも Q2 とも違う要素が無い"
  jq -e --arg q1 "${Q1}" '[.questions[]? | select(.id == $q1)] | length == 0' "${J}" >/dev/null \
    || ng ".questions に答えた Q1（${Q1}）の id の要素が残っている"
fi

P="${W}/prompt2.txt"
if [ ! -f "${P}" ]; then
  ng "prompt2.txt ができていない（代役が起動していないか SAKKA_PROMPT_FILE が無い）"
else
  grep -qF '目印の依頼: rename-7d3' "${P}" || ng "prompt2.txt に「目印の依頼: rename-7d3」が無い"
  grep -qF "${Q1T}" "${P}" || ng "prompt2.txt に「${Q1T}」が無い"
  grep -qF "${Q2T}" "${P}" || ng "prompt2.txt に「${Q2T}」が無い"
  grep -F "${ANS}" "${P}" | grep -qF '代理' || ng "prompt2.txt の「${ANS}」を含む行に「代理」が無い"
fi

exit "${fail}"
