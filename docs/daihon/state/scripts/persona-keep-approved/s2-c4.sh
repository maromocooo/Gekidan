#!/usr/bin/env bash
# daihon-check: persona-keep-approved/s2-c4
# def-hash: sha256:61a5232079e51d5a5b40add269ccbe804b07fee38023aad12413f20fe1b1397f
# 代役がシナリオの行を足すだけでペルソナを変えないとき、承認済みの印も承認の案内も出ず、solo-dev が承認済みのまま残るか確かめる

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ] || [ ! -x "${ROOT}/.tools/bin/daihon" ]; then
  echo "sakka か daihon の実行ファイルが無いので、この環境では確かめられない"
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
awk '{ print } /^### セッション\$/ { print "- \`session-english\` [P3] @solo-dev: 出力を英語に切り替える" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
echo "足しました。"
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

PATH="${ROOT}/.tools/bin:${PATH}" daihon status > "${W}/status.txt" 2>&1
scode=$?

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
  jq -e '.approvals == []' "${J}" >/dev/null \
    || ng ".approvals が空の配列でない（$(jq -c '.approvals' "${J}")）"
  jq -e '[.changes[]? | tostring | select(contains("ペルソナ"))] | length == 0' "${J}" >/dev/null \
    || ng ".changes に「ペルソナ」を含む要素がある（$(jq -c '.changes' "${J}")）"
fi

if grep -qF '承認済みのペルソナを変えた' "${W}/err.txt"; then
  ng "err.txt に「承認済みのペルソナを変えた」がある"
fi
if grep -qF 'daihon approve persona' "${W}/err.txt"; then
  ng "err.txt に「daihon approve persona」がある"
fi

# daihon status のペルソナの欄（「ペルソナ」の見出しの行から次の空行まで）
awk '/^ペルソナ$/ { f = 1; next } f == 1 && /^[[:space:]]*$/ { f = 0 } f == 1 { print }' "${W}/status.txt" > "${W}/personas.txt"
if [ ! -s "${W}/personas.txt" ]; then
  ng "daihon status にペルソナの欄が無い（exit=${scode}）: $(head -c 300 "${W}/status.txt" | tr '\n' ' ')"
elif ! grep -F 'solo-dev' "${W}/personas.txt" | grep -qF '承認済み'; then
  ng "daihon status のペルソナの欄で solo-dev が「承認済み」と出ない: $(tr '\n' ' ' < "${W}/personas.txt")"
fi

exit "${fail}"
