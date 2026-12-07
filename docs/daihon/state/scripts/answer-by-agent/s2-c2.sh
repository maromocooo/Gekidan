#!/usr/bin/env bash
# daihon-check: answer-by-agent/s2-c2
# def-hash: sha256:fef5cc2fa3ee6f04f32b0c827587d205b32eda1b1933eaa4e6b5fa30f1f1fb09
# 目印 DAIHON_AGENT=secretary-x のある呼び手が sakka answer に by が owner の答えを渡すと、
# エージェントを起動せず何も書き換えずに断られる。by が proxy の答えは受け付けられ、
# プロンプト・--json の answered_by・問答の記録に目印の値が残る。
set -u

# 中から呼ばれた印があれば、印を外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
for c in jq git; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: ${ROOT}/.tools/bin/sakka が無い"
  exit 1
fi
export PATH="${ROOT}/.tools/bin:${PATH}"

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

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" sakka brief "${W}/brief.md" --json --root . > "${W}/out1.json" 2> "${W}/err1.txt"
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

# 控え
head0="$(git rev-parse HEAD 2>&1)"
sakka sessions --json --root . > "${W}/sessions0.json" 2>&1

fail=0
ng() { echo "NG: $1"; fail=1; }

# --- 1 回目: by が owner の答え（代役は起動のたびに calls-bad に 1 行足す） ---
cat > "${W}/agent-bad.sh" <<EOF
echo called >> "${W}/calls-bad"
EOF
jq -n --arg id "${Q1}" '{answers: [{id: $id, answer: "yes", by: "owner"}]}' > "${W}/a-owner.json" \
  || { echo "NG: a-owner.json を作れない"; exit 1; }

DAIHON_AGENT=secretary-x SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent-bad.sh" \
  sakka answer "${W}/a-owner.json" --session "${S}" --json --root . > "${W}/out-o.txt" 2>&1
code_o=$?
echo "exit=${code_o}"

if [ "${code_o}" -eq 0 ]; then
  ng "1 回目（by が owner）の sakka answer が exit=0 で通った（断られなかった）: $(head -c 300 "${W}/out-o.txt" | tr '\n' ' ')"
fi
grep -qF 'DAIHON_AGENT' "${W}/out-o.txt" \
  || ng "1 回目の出力に DAIHON_AGENT が無い: $(head -c 300 "${W}/out-o.txt" | tr '\n' ' ')"
[ -e "${W}/calls-bad" ] && ng "1 回目で calls-bad ができた（代役が起動した）"
head1="$(git rev-parse HEAD 2>&1)"
[ "${head1}" = "${head0}" ] || ng "1 回目のあと git rev-parse HEAD が控えと違う（${head0} → ${head1}）"
sakka sessions --json --root . > "${W}/sessions1.json" 2>&1
cmp -s "${W}/sessions0.json" "${W}/sessions1.json" \
  || ng "1 回目のあと sakka sessions --json --root . の出力が控えと違う"

# --- 2 回目: by が proxy の答え（代役は sakka-answer の s1-c1 の agent2.sh） ---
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
  '{answers: [{id: $id, answer: "other", text: $text, by: "proxy"}]}' > "${W}/a-proxy.json" \
  || { echo "NG: a-proxy.json を作れない"; exit 1; }

DAIHON_AGENT=secretary-x SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent2.sh" \
  sakka answer "${W}/a-proxy.json" --session "${S}" --json --root . > "${W}/out-p.json" 2> "${W}/err-p.txt"
code_p=$?
echo "exit=${code_p}"

if [ "${code_p}" -ne 0 ]; then
  ng "2 回目（by が proxy）の sakka answer の終了コードが 0 でない（exit=${code_p}）: $(head -c 300 "${W}/err-p.txt" | tr '\n' ' ')"
fi

J="${W}/out-p.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  ng "out-p.json が JSON として読めない"
else
  by="$(jq -r '.answered_by.by' "${J}")"
  [ "${by}" = "proxy" ] || ng "out-p.json の .answered_by.by が proxy でない: ${by}"
  ag="$(jq -r '.answered_by.agent' "${J}")"
  [ "${ag}" = "secretary-x" ] || ng "out-p.json の .answered_by.agent が secretary-x でない: ${ag}"

  sd="$(jq -r '.session_dir // empty' "${J}")"
  if [ -z "${sd}" ]; then
    ng "out-p.json に .session_dir が無い"
  else
    case "${sd}" in
      /*) ;;
      *) sd="${W}/app/${sd}" ;;
    esac
    if [ ! -d "${sd}" ]; then
      ng ".session_dir（${sd}）がフォルダとして無い"
    elif ! grep -rqF 'secretary-x' "${sd}"; then
      ng ".session_dir の下のファイルに secretary-x が無い"
    fi
  fi
fi

P="${W}/prompt2.txt"
if [ ! -f "${P}" ]; then
  ng "prompt2.txt ができていない（代役が起動していない）"
else
  lines="$(grep -F "${ANS}" "${P}")"
  if [ -z "${lines}" ]; then
    ng "prompt2.txt に「${ANS}」を含む行が無い"
  else
    printf '%s\n' "${lines}" | grep -F '代理' | grep -qF 'secretary-x' \
      || ng "prompt2.txt の「${ANS}」を含む行に「代理」と「secretary-x」の両方がある行が無い"
  fi
fi

exit "${fail}"
