#!/usr/bin/env bash
# daihon-check: sakka-answer/s2-c1
# def-hash: sha256:a387a186801bd1b7666bf7cd390474431429698c8ec2790b4776db0375fedcc5
# sakka answer が、無い id・形の合わない答え・無い問答を断り、代役を起動せず何も書き換えないことを確かめる（代役のエージェントを使う）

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
if [ -z "${S}" ] || [ -z "${Q1}" ]; then
  echo "NG: 準備の out1.json から .session・.questions[0].id を取れない"
  exit 1
fi

# --- 控え ---
HEAD0="$(git rev-parse HEAD)"
PATH="${ROOT}/.tools/bin:${PATH}" sakka sessions --json --root . > "${W}/sessions0.json" 2>/dev/null
scode0=$?

# --- 代役を替える ---
cat > "${W}/agent-bad.sh" <<EOF
echo called >> "${W}/calls-bad"
echo "書きました。"
EOF

jq -n '{answers: [{id: "q-nope", answer: "yes", text: "それで", by: "owner"}]}' > "${W}/a.json"
jq -n --arg id "${Q1}" '{answers: [{id: $id, answer: "maybe", text: "それで", by: "owner"}]}' > "${W}/b.json"
jq -n --arg id "${Q1}" '{answers: [{id: $id, answer: "other", by: "owner"}]}' > "${W}/c.json"
jq -n --arg id "${Q1}" '{answers: [{id: $id, answer: "yes", text: "それで進めてください", by: "owner"}]}' > "${W}/d.json"

fail=0
ng() { echo "NG: $1"; fail=1; }

for k in a b c d; do
  if [ "${k}" = "d" ]; then sess="no-such-session"; else sess="${S}"; fi
  SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent-bad.sh" PATH="${ROOT}/.tools/bin:${PATH}" \
    sakka answer "${W}/${k}.json" --session "${sess}" --root . > "${W}/out-${k}.txt" 2>&1
  code=$?
  echo "(${k}) exit=${code}"
  if [ "${code}" -eq 0 ]; then
    ng "(${k}) の sakka answer の終了コードが 0（断られていない）: $(head -c 200 "${W}/out-${k}.txt" | tr '\n' ' ')"
  fi
done

grep -qF 'q-nope' "${W}/out-a.txt" || ng "(a) の出力に q-nope が無い: $(head -c 200 "${W}/out-a.txt" | tr '\n' ' ')"

[ -e "${W}/calls-bad" ] && ng "calls-bad ができている（代役が起動した）"

HEAD1="$(git rev-parse HEAD)"
[ "${HEAD0}" = "${HEAD1}" ] || ng "git rev-parse HEAD が控えと違う（${HEAD0} → ${HEAD1}）"

PATH="${ROOT}/.tools/bin:${PATH}" sakka sessions --json --root . > "${W}/sessions1.json" 2>/dev/null
scode1=$?
if [ "${scode0}" -ne "${scode1}" ] || ! cmp -s "${W}/sessions0.json" "${W}/sessions1.json"; then
  ng "sakka sessions --json --root . の出力が控えと違う"
fi

exit "${fail}"
