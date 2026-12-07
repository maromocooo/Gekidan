#!/usr/bin/env bash
# daihon-check: persona-keep-approved/s1-c3
# def-hash: sha256:cafd8ad56f18b6ac127f75709084909aa37509ae3ed6e1b487c9dac4bc4e2ff7
# sakka brief の始めの文の 2 章に承認済みのペルソナの決まりがあり、3 章のペルソナの行に承認の様子が出るか確かめる（代役のエージェントを使う）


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
printf '%s\n' "\${DAIHON_AGENT:-}" > "${W}/mark.txt"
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
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ "${code}" -ne 0 ]; then
  ng "sakka brief の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
fi

if [ ! -f "${W}/prompt.txt" ]; then
  ng "prompt.txt ができていない（代役が起動していないか SAKKA_PROMPT_FILE が無い）"
  exit 1
fi

# 「# 2.」で始まる行から「# 3.」で始まる行の前まで
awk '/^# 3\./ { f = 0 } /^# 2\./ { f = 1 } f' "${W}/prompt.txt" > "${W}/sec2.txt"
# 「# 3.」で始まる行から「# 4.」で始まる行の前まで
awk '/^# 4\./ { f = 0 } /^# 3\./ { f = 1 } f' "${W}/prompt.txt" > "${W}/sec3.txt"

if [ ! -s "${W}/sec2.txt" ]; then
  ng "prompt.txt に「# 2.」で始まる行が無い"
elif ! grep -F '承認済みのペルソナ' "${W}/sec2.txt" | grep -F '新しい種類の使い手' | grep -qF '質問'; then
  ng "prompt.txt の 2 章に「承認済みのペルソナ」と「新しい種類の使い手」と「質問」を含む行が無い"
fi

if [ ! -s "${W}/sec3.txt" ]; then
  ng "prompt.txt に「# 3.」で始まる行が無い"
else
  if ! grep -F '@solo-dev' "${W}/sec3.txt" | grep -F '承認済み' | grep -vqF '承認後に変更あり'; then
    ng "prompt.txt の 3 章に「@solo-dev」と「承認済み」を含み「承認後に変更あり」を含まない行が無い"
  fi
  if ! grep -F '@two-machine-dev' "${W}/sec3.txt" | grep -qF '承認後に変更あり'; then
    ng "prompt.txt の 3 章に「@two-machine-dev」と「承認後に変更あり」を含む行が無い"
  fi
fi

exit "${fail}"
