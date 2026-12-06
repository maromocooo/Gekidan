#!/usr/bin/env bash
# daihon-check: sakka-in-agent/s2-c1
# def-hash: sha256:0bd61d3cb5906321dfd870cc7cb06474412a6e25b2cfaddfe41bce233f42d621
# sakka brief は SAKKA_AGENT_CMD ではなく SAKKA_AGENT_ONESHOT_CMD を起動することを確かめる（代役のエージェントを使う）

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: ${ROOT}/.tools/bin/sakka が無い"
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

Q1='名前に使える文字を絞りますか？'
Q2='一覧に古い名前も出しますか？'
R1='絞らない'
R2='出さない'
E1='まずは自由に付けられるほうが手間が少ない'
E2='一覧が長くなるのを避けたい'

cat > "${W}/agent.sh" <<EOF
cp "\${SAKKA_PROMPT_FILE}" "${W}/prompt.txt"
printf '%s\n' "\${DAIHON_AGENT:-}" > "${W}/mark.txt"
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

cat > "${W}/interactive.sh" <<EOF
printf '%s\n' interactive >> "${W}/which.txt"
EOF
cat > "${W}/oneshot.sh" <<EOF
printf '%s\n' oneshot >> "${W}/which.txt"
sh "${W}/agent.sh"
EOF

SAKKA_AGENT_CMD="sh ${W}/interactive.sh" SAKKA_AGENT_ONESHOT_CMD="sh ${W}/oneshot.sh" PATH="${ROOT}/.tools/bin:${PATH}" \
  sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

if [ ! -f "${W}/which.txt" ]; then
  echo "NG: which.txt ができていない（どちらのコマンドも起動していない。exit=${code}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
  exit 1
fi

got="$(cat "${W}/which.txt")"
echo "which.txt: $(printf '%s' "${got}" | tr '\n' ' ')"
if [ "${got}" != "oneshot" ]; then
  echo "NG: which.txt が oneshot の 1 行だけでない（中身: $(printf '%s' "${got}" | tr '\n' ' ')）"
  exit 1
fi
exit 0
