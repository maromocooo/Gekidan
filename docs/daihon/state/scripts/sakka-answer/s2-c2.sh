#!/usr/bin/env bash
# daihon-check: sakka-answer/s2-c2
# def-hash: sha256:0f063964e5fbba9a79833862d02e1fe87920c4ec662485e90705603756336399
# sakka brief のあと、既定の claude で sakka answer を回すと、偽の claude が起動し、会話を続ける引数（--resume・--continue・-c・-r）が無いことを確かめる

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、目印の無いシェルが要る準備（sakka brief）を実行できない"
  exit 77
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: .tools/bin/sakka が無い"
  exit 1
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

# --- sakka-answer の s1-c1 と同じ準備（sakka brief まで） ---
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
  echo "NG: 準備の sakka brief の終了コードが 0 でない（exit=${code1}）: $(head -c 300 "${W}/err1.txt" | tr '\n' ' ')"
  exit 1
fi
S="$(jq -r '.session // empty' "${W}/out1.json" 2>/dev/null)"
Q1="$(jq -r '.questions[0].id // empty' "${W}/out1.json" 2>/dev/null)"
if [ -z "${S}" ] || [ -z "${Q1}" ]; then
  echo "NG: 準備の out1.json から .session・.questions[0].id を取れない"
  exit 1
fi

# --- 偽の claude（sakka-in-agent の s2-c2 と同じ）: 引数を 1 つずつ（改行は空白にして）1 行ずつ args-<回>.txt に書き、0 で終わる ---
mkdir -p "${W}/fakebin"
cat > "${W}/fakebin/claude" <<EOF
#!/bin/sh
n=1
while [ -e "${W}/args-\${n}.txt" ]; do n=\$((n + 1)); done
: > "${W}/args-\${n}.txt"
for a in "\$@"; do
  printf '%s' "\${a}" | tr '\n\r' '  ' >> "${W}/args-\${n}.txt"
  printf '\n' >> "${W}/args-\${n}.txt"
done
exit 0
EOF
chmod +x "${W}/fakebin/claude"

# Q1 への正しい答え
jq -n --arg id "${Q1}" --arg text "${ANS}" \
  '{answers: [{id: $id, answer: "other", text: $text, by: "proxy"}]}' > "${W}/answers.json" \
  || { echo "NG: 答えのファイルを作れない"; exit 1; }

SAKKA_AGENT_CMD= SAKKA_AGENT_ONESHOT_CMD= SAKKA_AGENT= \
  PATH="${W}/fakebin:${ROOT}/.tools/bin:${PATH}" sakka answer "${W}/answers.json" --session "${S}" --agent claude --json --no-commit --root . > "${W}/out2.txt" 2> "${W}/err2.txt"
echo "answer exit=$?"

fail=0
ng() { echo "NG: $1"; fail=1; }

count=0
for f in "${W}"/args-*.txt; do
  [ -e "${f}" ] && count=$((count + 1))
done
if [ "${count}" -eq 0 ]; then
  echo "NG: 偽の claude が起動していない: $(head -c 300 "${W}/err2.txt" | tr '\n' ' ')"
  exit 1
fi

# 2000 文字を超える引数（プロンプトの本文）を除く
for f in "${W}"/args-*.txt; do
  LC_ALL=en_US.UTF-8 awk 'length($0) <= 2000' "${f}"
done > "${W}/short-args.txt"

echo "--- sakka answer で起動した claude の引数（長いものを除く）"
cat "${W}/short-args.txt"

for bad in '--resume' '--continue' '-c' '-r'; do
  if grep -qxF -- "${bad}" "${W}/short-args.txt"; then
    ng "偽の claude の引数に「${bad}」がある"
  fi
done

exit "${fail}"
