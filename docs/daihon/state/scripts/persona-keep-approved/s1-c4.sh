#!/usr/bin/env bash
# daihon-check: persona-keep-approved/s1-c4
# def-hash: sha256:85a6e7661023e1a29a4268c9d905e688823bc89149065c572ad2863ce64b57e3
# s1-c3 の sakka brief のあと、代役が承認済みのペルソナ solo-dev を書き換える形で sakka answer を走らせ、
# 始めの文の 2 章の決まりと、--json の approved_personas_changed と approvals を確かめる（代役のエージェントを使う）

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "sakka の実行ファイルが無いので、この環境では確かめられない"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: 見本 Daihon/examples/v2 が無い"
  exit 1
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

# --- s1-c3 と同じ準備 ---
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}/app" || { echo "NG: 写しに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

cat > "${W}/brief.md" <<'EOF'
## やってほしいこと
目印の依頼: rename-7d3
EOF

cat > "${W}/agent.sh" <<EOF
cp "\${SAKKA_PROMPT_FILE}" "${W}/prompt.txt"
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
cat <<'OUT'
足しました。

\`\`\`sakka-questions
[
  {"question": "名前に使える文字を絞りますか？", "recommend": "絞らない", "reason": "まずは自由に付けられるほうが手間が少ない"},
  {"question": "一覧に古い名前も出しますか？", "recommend": "出さない", "reason": "一覧が長くなるのを避けたい"}
]
\`\`\`
OUT
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code1=$?
echo "brief exit=${code1}"

S="$(jq -r '.session // empty | strings' "${W}/out.json" 2>/dev/null)"
Q1="$(jq -r '.questions[0].id // empty | strings' "${W}/out.json" 2>/dev/null)"
if [ -z "${S}" ] || [ -z "${Q1}" ]; then
  echo "NG: s1-c3 の sakka brief の出力から .session か .questions[0].id が取れない（exit=${code1}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
  exit 1
fi

# --- s1-c4 の代役と答え ---
cat > "${W}/agent2.sh" <<EOF
cp "\${SAKKA_PROMPT_FILE}" "${W}/prompt2.txt"
awk 'p { \$0 = \$0 "場面に合わせて、出力を英語にも切り替えたい。" } { print; p = (\$0 == "## 目的") }' daihon/personas/solo-dev.md > daihon/personas/solo-dev.md.tmp && mv daihon/personas/solo-dev.md.tmp daihon/personas/solo-dev.md
echo "書き換えました。"
EOF

jq -n --arg id "${Q1}" '{answers: [{id: $id, answer: "yes", text: "それで進めてください", by: "proxy"}]}' > "${W}/answers.json" \
  || { echo "NG: 答えのファイルを作れない"; exit 1; }

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent2.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka answer "${W}/answers.json" --session "${S}" --json --root . > "${W}/out2.json" 2> "${W}/err2.txt"
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ "${code}" -ne 0 ]; then
  ng "sakka answer の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${W}/err2.txt" | tr '\n' ' ')"
fi

if [ ! -f "${W}/prompt2.txt" ]; then
  ng "prompt2.txt ができていない（代役が起動していないか SAKKA_PROMPT_FILE が無い）"
else
  # 「# 2.」で始まる行から「# 3.」で始まる行の前まで
  awk '/^# 3\./ { f = 0 } /^# 2\./ { f = 1 } f' "${W}/prompt2.txt" > "${W}/sec2.txt"
  if [ ! -s "${W}/sec2.txt" ]; then
    ng "prompt2.txt に「# 2.」で始まる行が無い"
  elif ! grep -F '承認済みのペルソナ' "${W}/sec2.txt" | grep -F '新しい種類の使い手' | grep -qF '質問'; then
    ng "prompt2.txt の 2 章に「承認済みのペルソナ」と「新しい種類の使い手」と「質問」を含む行が無い"
  fi
fi

J="${W}/out2.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  ng "sakka answer の出力が JSON として読めない: $(head -c 300 "${W}/err2.txt" | tr '\n' ' ')"
else
  jq -e '.approved_personas_changed == ["solo-dev"]' "${J}" >/dev/null \
    || ng ".approved_personas_changed が [\"solo-dev\"] でない（$(jq -c '.approved_personas_changed' "${J}")）"
  jq -e '[.approvals[]? | tostring | contains("daihon approve persona solo-dev")] | any' "${J}" >/dev/null \
    || ng ".approvals に「daihon approve persona solo-dev」を含む要素が無い（$(jq -c '.approvals' "${J}")）"
fi

exit "${fail}"
