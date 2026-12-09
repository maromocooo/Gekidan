#!/usr/bin/env bash
# daihon-check: sakka-writing-mark/s1-c2
# def-hash: sha256:036b1e6ffc6777131a1ddf22729db6df8dc9c94a28fc793a9734e860807261fb
# sakka write がエージェントの失敗（exit 3）で終わっても、印は動いているあいだにあり、終わると消える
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

# 代役のエージェント: 印を seen.json に写し、台本を変えずに exit 3
cat > "${W}/agent.sh" <<EOF
W='${W}'
if [ -f .kantoku/sakka-writing.json ]; then
  cp .kantoku/sakka-writing.json "\${W}/seen.json"
fi
exit 3
EOF

SAKKA_AGENT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka write --root . > "${W}/write.txt" 2>&1 < /dev/null
code=$?
echo "exit=${code}"

fail=0
if [ ! -f "${W}/seen.json" ]; then
  echo "NG: エージェントの実行中に .kantoku/sakka-writing.json が無かった（seen.json が無い）: $(head -c 300 "${W}/write.txt" | tr '\n' ' ')"
  fail=1
elif ! jq -e . "${W}/seen.json" >/dev/null 2>&1; then
  echo "NG: 印の中身が JSON として読めない"
  fail=1
elif ! jq -e '.command == "write"' "${W}/seen.json" >/dev/null 2>&1; then
  echo "NG: 印の .command が write でない: $(jq -c '.command' "${W}/seen.json")"
  fail=1
fi

if [ -e .kantoku/sakka-writing.json ]; then
  echo "NG: 終わったあとも .kantoku/sakka-writing.json が残っている"
  fail=1
fi

exit "${fail}"
