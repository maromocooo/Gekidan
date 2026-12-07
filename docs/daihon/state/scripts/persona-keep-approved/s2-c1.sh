#!/usr/bin/env bash
# daihon-check: persona-keep-approved/s2-c1
# def-hash: sha256:20c9ba0b99613c6bf7980f146a5e93e72805573b445285304714bb7cff1618e1
# 代役が承認済みのペルソナ solo-dev の目的に 1 文を足したとき、sakka brief の締めで分けて知らせ、承認の案内と commit が今までどおり出るか確かめる

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi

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

ADD='場面に合わせて、出力を英語にも切り替えたい。'

cat > "${W}/agent.sh" <<EOF
awk '{ print } /^### セッション\$/ { print "- \`session-english\` [P3] @solo-dev: 出力を英語に切り替える" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
awk -v add='${ADD}' 'f == 1 { print \$0 add; f = 0; next } { print } /^## 目的\$/ { f = 1 }' daihon/personas/solo-dev.md > daihon/personas/solo-dev.md.tmp && mv daihon/personas/solo-dev.md.tmp daihon/personas/solo-dev.md
echo "足しました。"
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

git show HEAD:daihon/personas/solo-dev.md > "${W}/show.txt" 2>&1

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ "${code}" -ne 0 ]; then
  ng "sakka brief の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
fi

J="${W}/out.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない"
else
  jq -e '.ok == true' "${J}" >/dev/null || ng ".ok が true でない"
  jq -e '.approved_personas_changed == ["solo-dev"]' "${J}" >/dev/null \
    || ng ".approved_personas_changed が [\"solo-dev\"] でない（$(jq -c '.approved_personas_changed' "${J}")）"
  jq -e '[.changes[]? | strings | select(startswith("~ ペルソナ @solo-dev"))] | length > 0' "${J}" >/dev/null \
    || ng ".changes に「~ ペルソナ @solo-dev」で始まる要素が無い（$(jq -c '.changes' "${J}")）"
  jq -e '[.approvals[]? | tostring | select(contains("daihon approve persona solo-dev"))] | length > 0' "${J}" >/dev/null \
    || ng ".approvals に「daihon approve persona solo-dev」を含む要素が無い（$(jq -c '.approvals' "${J}")）"
  jq -e '.commit.made == true' "${J}" >/dev/null || ng ".commit.made が true でない"
fi

if ! grep -F '承認済みのペルソナを変えた' "${W}/err.txt" | grep -qF 'solo-dev'; then
  ng "err.txt に「承認済みのペルソナを変えた」と「solo-dev」を含む行が無い"
fi

if ! grep -qF "${ADD}" "${W}/show.txt"; then
  ng "git show HEAD:daihon/personas/solo-dev.md の出力に「${ADD}」が無い"
fi

exit "${fail}"
