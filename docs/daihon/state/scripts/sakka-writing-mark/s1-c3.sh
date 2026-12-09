#!/usr/bin/env bash
# daihon-check: sakka-writing-mark/s1-c3
# def-hash: sha256:41439e2fbc9924f4e171697f1296bb6fc395b0a65ca7bbefbd45d4ee83bbbf9b
# ほかの sakka が置き直した印（pid が自分でない）は、sakka brief が終わっても消さない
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
P=""
cleanup() {
  if [ -n "${P}" ]; then
    kill "${P}" 2>/dev/null
    wait "${P}" 2>/dev/null
  fi
  rm -rf "${W}"
}
trap cleanup EXIT

# 準備 C
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}/app" || exit 1
git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 準備の git commit ができない"; exit 1; }

cat > "${W}/brief.md" <<'EOF'
## やってほしいこと
セッションの名前を後から変えられるようにしてほしい。
EOF

# 動いているプロセスを 1 つ作る（出力の口は握らせない）
sleep 60 </dev/null >/dev/null 2>&1 &
P=$!
echo "${P}" > "${W}/p"

cat > "${W}/agent.sh" <<EOF
W='${W}'
p=\$(cat "\${W}/p")
mkdir -p .kantoku
printf '{"pid":%s,"command":"brief","started_at":"2026-12-09T10:00:00+09:00"}\n' "\${p}" > .kantoku/sakka-writing.json
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
PP="${P}"
P=""

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: sakka brief の終了コードが ${code}（0 でない）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
  fail=1
fi

if [ ! -f .kantoku/sakka-writing.json ]; then
  echo "NG: 終わったあと .kantoku/sakka-writing.json が無い（ほかの pid の印を消した）"
  fail=1
elif ! jq -e . .kantoku/sakka-writing.json >/dev/null 2>&1; then
  echo "NG: 終わったあとの .kantoku/sakka-writing.json が JSON として読めない"
  fail=1
else
  if ! jq -e --argjson p "${PP}" '.pid == $p' .kantoku/sakka-writing.json >/dev/null 2>&1; then
    echo "NG: 印の .pid が ${PP} でない: $(jq -c '.pid' .kantoku/sakka-writing.json)"
    fail=1
  fi
  if ! jq -e '.started_at == "2026-12-09T10:00:00+09:00"' .kantoku/sakka-writing.json >/dev/null 2>&1; then
    echo "NG: 印の .started_at が 2026-12-09T10:00:00+09:00 でない: $(jq -c '.started_at' .kantoku/sakka-writing.json)"
    fail=1
  fi
fi

exit "${fail}"
