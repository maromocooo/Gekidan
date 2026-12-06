#!/usr/bin/env bash
# daihon-check: sakka-in-agent/s3-c1
# def-hash: sha256:4af65a062edf55829a6b97dbfbe757f0c4cdd28755129dd9cf1b42439cdf2027
# 呼ぶ側に目印（caller-x）があるとき、起動したエージェントにその目印が付き、新しいペルソナの承認の案内と差分の行が出ることを確かめる（代役のエージェントを使う）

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
mkdir -p daihon/personas
cat > daihon/personas/night-dev.md <<'PERSONA'
---
id: night-dev
name: 夜に作業する人
---

## 人物像
仕事が終わった夜に、短い時間で作業を進める。

## 目的
寝る前に作業の状態を残しておきたい。

## 前提知識
- シェルの基本操作は分かる
PERSONA
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える"; print "- \`night-backup\` [P2] @night-dev: 夜のうちにセッションを書き出しておく" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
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

DAIHON_AGENT=caller-x SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ "${code}" -ne 0 ]; then
  ng "sakka brief の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
fi

if [ ! -f "${W}/mark.txt" ]; then
  ng "mark.txt ができていない（代役が起動していない）"
else
  mark="$(cat "${W}/mark.txt")"
  [ "${mark}" = "caller-x" ] || ng "mark.txt が caller-x でない（${mark}）"
fi

if ! jq -e . "${W}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない"
else
  J="${W}/out.json"
  jq -e '[.approvals[]? | tostring | select(contains("daihon approve persona night-dev"))] | length > 0' "${J}" >/dev/null \
    || ng ".approvals に「daihon approve persona night-dev」を含む要素が無い（$(jq -c '.approvals' "${J}" | head -c 200)）"
  jq -e '[.changes[]? | tostring | select(contains("night-dev"))] | length > 0' "${J}" >/dev/null \
    || ng ".changes に night-dev を含む要素が無い（$(jq -c '.changes' "${J}" | head -c 300)）"
fi

exit "${fail}"
