#!/usr/bin/env bash
# daihon-check: sakka-in-agent/s1-c1
# def-hash: sha256:cc08ceea2200ca34a07aec7f1738ed970c6452eaee658d9858328f6ff2a4b21a
# sakka brief で依頼のファイルから 1 回書き、決まった形の JSON で返ることを確かめる（代役のエージェントを使う）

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

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ "${code}" -ne 0 ]; then
  ng "sakka brief の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
fi

if ! jq -e . "${W}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない"
else
  J="${W}/out.json"
  jq -e '.ok == true' "${J}" >/dev/null || ng ".ok が true でない"
  jq -e '.validate.errors == 0' "${J}" >/dev/null || ng ".validate.errors が 0 でない"
  jq -e '[.changes[]? | strings | select(startswith("+ session-rename"))] | length > 0' "${J}" >/dev/null \
    || ng ".changes に「+ session-rename」で始まる要素が無い"
  jq -e '(.questions | type) == "array" and (.questions | length) == 2' "${J}" >/dev/null \
    || ng ".questions が 2 個でない"
  jq -e --arg q1 "${Q1}" --arg q2 "${Q2}" '[.questions[]?.question] | sort == ([$q1, $q2] | sort)' "${J}" >/dev/null \
    || ng ".questions の question が代役の出した 2 つの問いと同じでない"
  jq -e '[.questions[]?.id | select(type == "string" and length > 0)] | length == 2 and (unique | length) == 2' "${J}" >/dev/null \
    || ng ".questions の id が 2 つとも空でなく互いに違う、になっていない"
  jq -e --arg q "${Q1}" --arg r "${R1}" --arg e "${E1}" \
    '[.questions[]? | select(.question == $q and .recommend == $r and .reason == $e)] | length == 1' "${J}" >/dev/null \
    || ng "1 つ目の問いの recommend か reason が代役の出したものと同じでない"
  jq -e --arg q "${Q2}" --arg r "${R2}" --arg e "${E2}" \
    '[.questions[]? | select(.question == $q and .recommend == $r and .reason == $e)] | length == 1' "${J}" >/dev/null \
    || ng "2 つ目の問いの recommend か reason が代役の出したものと同じでない"
fi

if [ ! -f "${W}/prompt.txt" ]; then
  ng "prompt.txt ができていない（代役が起動していないか SAKKA_PROMPT_FILE が無い）"
else
  grep -qF '目印の依頼: rename-7d3' "${W}/prompt.txt" || ng "prompt.txt に「目印の依頼: rename-7d3」が無い"
  grep -qF 'sakka-questions' "${W}/prompt.txt" || ng "prompt.txt に sakka-questions が無い"
fi

if [ ! -f "${W}/mark.txt" ]; then
  ng "mark.txt ができていない"
else
  mark="$(cat "${W}/mark.txt")"
  [ "${mark}" = "sakka-agent" ] || ng "mark.txt が sakka-agent でない（${mark}）"
fi

exit "${fail}"
