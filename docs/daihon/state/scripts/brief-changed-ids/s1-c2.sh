#!/usr/bin/env bash
# daihon-check: brief-changed-ids/s1-c2
# def-hash: sha256:7fd73e0eafe642c21fec2d116b6e3c53e544ba3d9461d6cb6631a09882303729
# sakka-answer の s1-c1 と同じ流れ（sakka brief → session-tag を足す代役で sakka answer）で、out1.json と out2.json の changed_ids を確かめる（代役のエージェントを使う）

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
  echo "NG: sakka brief の終了コードが 0 でない（exit=${code1}）: $(head -c 300 "${W}/err1.txt" | tr '\n' ' ')"
  exit 1
fi
if ! jq -e . "${W}/out1.json" >/dev/null 2>&1; then
  echo "NG: out1.json が JSON として読めない"
  exit 1
fi
S="$(jq -r '.session // empty' "${W}/out1.json")"
Q1="$(jq -r '.questions[0].id // empty' "${W}/out1.json")"
if [ -z "${S}" ] || [ -z "${Q1}" ]; then
  echo "NG: out1.json から .session・.questions[0].id を取れない"
  exit 1
fi

# --- 代役を替える（session-tag を足す） ---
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

if ! jq -e . "${W}/out2.json" >/dev/null 2>&1; then
  ng "out2.json が JSON として読めない（sakka answer の exit=${code}）: $(head -c 300 "${W}/err2.txt" | tr '\n' ' ')"
else
  want2='{"added":["session-tag"],"changed":[],"declined":[],"removed":[]}'
  got2="$(jq -c '.changed_ids' "${W}/out2.json")"
  [ "${got2}" = "${want2}" ] || ng "out2.json の .changed_ids が ${want2} でない（${got2}）"
fi

want1='["session-rename"]'
got1="$(jq -c '.changed_ids.added' "${W}/out1.json")"
[ "${got1}" = "${want1}" ] || ng "out1.json の .changed_ids.added が ${want1} でない（${got1}）"

exit "${fail}"
