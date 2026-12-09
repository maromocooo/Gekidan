#!/usr/bin/env bash
# daihon-check: sakka-writing-mark/s1-c1
# def-hash: sha256:a7e0dfd093249d261e3f5625825486a32b22b4ba5909d144c40fa79f4b419d6d
# sakka brief が、エージェントが動いているあいだだけ .kantoku/sakka-writing.json を置き、終わったら消す
set -u

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは確かめられない（目印の無いシェルが要る）" >&2
  exit 77
fi
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "中から呼ばれた印 GEKIDAN_INSIDE_RUN のあるシェルでは確かめられない" >&2
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無い" >&2
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: .tools/bin/sakka が無い"
  exit 1
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

# 準備 C
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}/app" || exit 1
git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 準備の git commit ができない"; exit 1; }

cat > "${W}/brief.md" <<'EOF'
## やってほしいこと
セッションの名前を後から変えられるようにしてほしい。
EOF

cat > "${W}/agent.sh" <<EOF
W='${W}'
if [ -f .kantoku/sakka-writing.json ]; then
  cp .kantoku/sakka-writing.json "\${W}/seen.json"
  p=\$(grep -o '"pid" *: *[0-9]*' .kantoku/sakka-writing.json | grep -o '[0-9]*\$')
  if [ -n "\${p}" ] && kill -0 "\${p}" 2>/dev/null; then
    : > "\${W}/alive"
  fi
fi
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: sakka brief の終了コードが ${code}（0 でない）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
  fail=1
fi

if [ ! -f "${W}/seen.json" ]; then
  echo "NG: エージェントの実行中に .kantoku/sakka-writing.json が無かった（seen.json が無い）"
  fail=1
elif ! jq -e . "${W}/seen.json" >/dev/null 2>&1; then
  echo "NG: 印の中身が JSON として読めない"
  fail=1
else
  if ! jq -e '.command == "brief"' "${W}/seen.json" >/dev/null 2>&1; then
    echo "NG: 印の .command が brief でない: $(jq -c '.command' "${W}/seen.json")"
    fail=1
  fi
  if ! jq -e '(.pid | type) == "number" and .pid > 0 and (.pid | floor) == .pid' "${W}/seen.json" >/dev/null 2>&1; then
    echo "NG: 印の .pid が 0 より大きい整数でない: $(jq -c '.pid' "${W}/seen.json")"
    fail=1
  fi
  if ! jq -e '(.started_at | type) == "string" and (.started_at | length) > 0' "${W}/seen.json" >/dev/null 2>&1; then
    echo "NG: 印の .started_at が空: $(jq -c '.started_at' "${W}/seen.json")"
    fail=1
  fi
fi

if [ ! -e "${W}/alive" ]; then
  echo "NG: 印の pid のプロセスがエージェントの実行中に生きていなかった（alive が無い）"
  fail=1
fi

if [ -e .kantoku/sakka-writing.json ]; then
  echo "NG: 終わったあとも .kantoku/sakka-writing.json が残っている"
  fail=1
fi

if ! jq -e '(.changes // []) | map(select(type == "string" and startswith("+ session-rename"))) | length > 0' "${W}/out.json" >/dev/null 2>&1; then
  echo "NG: out.json の .changes に「+ session-rename」で始まる要素が無い: $(head -c 300 "${W}/out.json" | tr '\n' ' ')"
  fail=1
fi

if git show --name-only --format= HEAD | grep -q '^\.kantoku/'; then
  echo "NG: 自動の commit に .kantoku/ のファイルが入っている"
  fail=1
fi

exit "${fail}"
