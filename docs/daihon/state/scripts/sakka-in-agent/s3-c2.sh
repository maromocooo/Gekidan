#!/usr/bin/env bash
# daihon-check: sakka-in-agent/s3-c2
# def-hash: sha256:810cd073e59519dbf8d663565e332ca402628128979c884b024d5b2796c56767
# sakka brief のあと、sakka sessions（--json と人が読む形）に問答・質問・差分の行が出ることを確かめる（代役のエージェントを使う）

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
echo "brief exit=${code}"

if ! jq -e 'type == "object"' "${W}/out.json" >/dev/null 2>&1; then
  echo "NG: sakka brief の出力が JSON として読めない（exit=${code}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
  exit 1
fi

PATH="${ROOT}/.tools/bin:${PATH}" sakka sessions --json --root . > "${W}/sessions.json" 2> "${W}/err-sj.txt"
echo "sessions --json exit=$?"
PATH="${ROOT}/.tools/bin:${PATH}" sakka sessions --root . > "${W}/sessions.txt" 2>&1
echo "sessions exit=$?"

fail=0
ng() { echo "NG: $1"; fail=1; }

B="${W}/out.json"
S="${W}/sessions.json"

if ! jq -e . "${S}" >/dev/null 2>&1; then
  ng "sakka sessions --json の出力が JSON として読めない: $(head -c 300 "${W}/err-sj.txt" | tr '\n' ' ')"
else
  if ! jq -e '(.sessions | type) == "array" and (.sessions | length) == 1' "${S}" >/dev/null 2>&1; then
    ng ".sessions が 1 個でない（$(jq -c '.sessions | length? // .' "${S}" 2>/dev/null | head -c 200)）"
  else
    bs="$(jq -c '.session' "${B}")"
    ss="$(jq -c '.sessions[0].session' "${S}")"
    if [ "${bs}" = "null" ] || [ "${bs}" != "${ss}" ]; then
      ng ".sessions[0].session（${ss}）が sakka brief の .session（${bs}）と同じでない"
    fi
    jq -e '(.sessions[0].questions | type) == "array" and (.sessions[0].questions | length) == 2' "${S}" >/dev/null 2>&1 \
      || ng ".sessions[0].questions が 2 個でない"
    bq="$(jq -c '[.questions[]? | {id, question}] | sort_by(.id)' "${B}")"
    sq="$(jq -c '[.sessions[0].questions[]? | {id, question}] | sort_by(.id)' "${S}")"
    if [ "${bq}" != "${sq}" ]; then
      ng ".sessions[0].questions の id と question が sakka brief の .questions と同じでない（sessions=${sq} brief=${bq}）"
    fi
    jq -e '[.sessions[0].changes[]? | strings | select(startswith("+ session-rename"))] | length > 0' "${S}" >/dev/null 2>&1 \
      || ng ".sessions[0].changes に「+ session-rename」で始まる要素が無い（$(jq -c '.sessions[0].changes' "${S}" | head -c 300)）"
  fi
fi

grep -qF "${Q1}" "${W}/sessions.txt" || ng "sakka sessions の出力に「${Q1}」が無い"
grep -qF 'session-rename' "${W}/sessions.txt" || ng "sakka sessions の出力に session-rename が無い"

exit "${fail}"
