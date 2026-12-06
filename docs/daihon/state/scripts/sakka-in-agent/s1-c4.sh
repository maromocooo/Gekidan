#!/usr/bin/env bash
# daihon-check: sakka-in-agent/s1-c4
# def-hash: sha256:b5878e8a9ba1ca6c59cbb73c82fa9ad58a7b4c704dc11205d3c3650e7794c835
# 依頼のファイルに「やってほしいこと」の見出しが無いときと、ファイルが無いときは、代役を起動せずに 0 でない終了コードで終わることを確かめる

if ! command -v git >/dev/null 2>&1; then
  echo "git が無いので確かめられない"
  exit 77
fi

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

# 見出しが「## メモ」と 1 行だけの依頼のファイル（「やってほしいこと」を含む見出しが無い）
cat > "${W}/brief.md" <<'EOF'
## メモ
目印の依頼: rename-7d3
EOF

# s1-c1 と同じ代役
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

fail=0
ng() { echo "NG: $1"; fail=1; }

# 1 つ目: 見出しの無い依頼のファイル
SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out1.txt" 2>&1
code1=$?
echo "exit=${code1}"

# 2 つ目: 存在しないファイル
SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/nothing.md" --json --root . > "${W}/out2.txt" 2>&1
code2=$?
echo "exit=${code2}"

if [ "${code1}" -eq 0 ]; then
  ng "見出しの無い依頼のファイルで終了コードが 0 になった"
fi
if [ "${code2}" -eq 0 ]; then
  ng "存在しないファイルで終了コードが 0 になった"
fi
if [ -e "${W}/mark.txt" ]; then
  ng "mark.txt ができている（代役が起動した）"
fi
if [ -e "${W}/prompt.txt" ]; then
  ng "prompt.txt ができている（代役が起動した）"
fi
if ! grep -qF 'やってほしいこと' "${W}/out1.txt"; then
  ng "1 つ目の出力に「やってほしいこと」が無い: $(head -c 300 "${W}/out1.txt" | tr '\n' ' ')"
fi

exit "${fail}"
