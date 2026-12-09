#!/usr/bin/env bash
# daihon-check: sakka-writing-mark/s2-c1
# def-hash: sha256:6fd83045f0c913659b392c0f21366c7e35d1dfe990d5015ab363b97fd88d442a
# デーモンが回していて sakka brief が断るときは、.kantoku/sakka-writing.json を置かない
set -u

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは確かめられない（目印の無いシェルが要る）" >&2
  exit 77
fi
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "中から呼ばれた印 GEKIDAN_INSIDE_RUN のあるシェルでは確かめられない" >&2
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

# デーモンが回している印
sleep 60 >/dev/null 2>&1 </dev/null &
P=$!
mkdir -p .kantoku
printf '{"pid":%s,"scenario":"session-handoff","started_at":"2026-12-09T10:00:00+09:00","ends_by":"2026-12-09T10:40:00+09:00"}\n' "${P}" > .kantoku/auto-fix-running.json

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

fail=0
if [ "${code}" -ne 75 ]; then
  echo "NG: sakka brief の終了コードが ${code}（75 でない）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
  fail=1
fi
if [ -e .kantoku/sakka-writing.json ]; then
  echo "NG: 断ったのに .kantoku/sakka-writing.json がある"
  fail=1
fi
if [ -e "${W}/seen.json" ]; then
  echo "NG: 断ったのにエージェントが印を見た（seen.json がある）"
  fail=1
fi

exit "${fail}"
