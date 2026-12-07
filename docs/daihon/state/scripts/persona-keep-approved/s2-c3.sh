#!/usr/bin/env bash
# daihon-check: persona-keep-approved/s2-c3
# def-hash: sha256:c67d50513279f9efd0a67a290c5aa9c4f576e393f199d616018e1a027b3abe67
# 代役が承認後に変更ありのペルソナ two-machine-dev の目的に 1 文を足したとき、承認済みの印は出ず、承認の案内は出るか確かめる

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

ADD='引き継ぎの理由も相手に残したい。'

cat > "${W}/agent.sh" <<EOF
awk '{ print } /^### セッション\$/ { print "- \`session-note\` [P3] @two-machine-dev: 引き継ぎにひとことの書き置きを添える" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
awk -v add='${ADD}' 'f == 1 { print \$0 add; f = 0; next } { print } /^## 目的\$/ { f = 1 }' daihon/personas/two-machine-dev.md > daihon/personas/two-machine-dev.md.tmp && mv daihon/personas/two-machine-dev.md.tmp daihon/personas/two-machine-dev.md
echo "足しました。"
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ "${code}" -ne 0 ]; then
  ng "sakka brief の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
fi

J="${W}/out.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない"
else
  jq -e '.approved_personas_changed == []' "${J}" >/dev/null \
    || ng ".approved_personas_changed が空の配列でない（$(jq -c '.approved_personas_changed' "${J}")）"
  jq -e '[.approvals[]? | tostring | select(contains("daihon approve persona two-machine-dev"))] | length > 0' "${J}" >/dev/null \
    || ng ".approvals に「daihon approve persona two-machine-dev」を含む要素が無い（$(jq -c '.approvals' "${J}")）"
fi

if grep -qF '承認済みのペルソナを変えた' "${W}/err.txt"; then
  ng "err.txt に「承認済みのペルソナを変えた」がある"
fi

exit "${fail}"
