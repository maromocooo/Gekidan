#!/usr/bin/env bash
# daihon-check: persona-keep-approved/s2-c2
# def-hash: sha256:57a71726ebf09ba473a1e145891a496090275be9f85447ee0bbd5c26eb5a15fb
# s2-c1 と同じ準備と sakka brief のあとに、sakka summary --since HEAD~1 が承認済みのペルソナの変更を分けて知らせ、承認の案内を出すか確かめる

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

# s2-c1 と同じ準備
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
bcode=$?
if [ "${bcode}" -ne 0 ]; then
  echo "NG: 準備の sakka brief の終了コードが 0 でない（exit=${bcode}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
  exit 1
fi

# このチェックの操作
PATH="${ROOT}/.tools/bin:${PATH}" sakka summary --since HEAD~1 --root . > "${W}/summary.txt" 2>&1
code=$?
echo "summary exit=${code}"
cat "${W}/summary.txt"

fail=0
ng() { echo "NG: $1"; fail=1; }

if ! grep -F '承認済みのペルソナを変えた' "${W}/summary.txt" | grep -qF 'solo-dev'; then
  ng "sakka summary の出力に「承認済みのペルソナを変えた」と「solo-dev」を含む行が無い"
fi
if ! grep -qF 'daihon approve persona solo-dev' "${W}/summary.txt"; then
  ng "sakka summary の出力に「daihon approve persona solo-dev」が無い"
fi

exit "${fail}"
