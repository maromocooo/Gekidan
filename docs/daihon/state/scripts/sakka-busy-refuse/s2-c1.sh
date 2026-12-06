#!/usr/bin/env bash
# daihon-check: sakka-busy-refuse/s2-c1
# def-hash: sha256:1e28351ef714aaa9e963571c390b8ffa635251d1b76b48e3baa6a6af212bb72a
# 印の pid のプロセスがもう終わっている（古い印）ときは、sakka brief --json が断らずに
# 代役のエージェントを呼び、一覧の変更を .changes に出すことを確かめる。

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、目印の無いシェルが要るこのチェックを実行できない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: ${ROOT}/.tools/bin/sakka が無い"
  exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

fail=0
ng() {
  echo "NG: $*"
  fail=1
}

cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" && cd "${W}/app" && git init -q && git add -A \
  && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 見本の準備に失敗した"; exit 1; }

# 終わったプロセスの番号（古い印）
sh -c 'exit 0' >/dev/null 2>&1 </dev/null &
Q=$!
wait "${Q}"

mkdir -p .kantoku
printf '{"pid":%s,"scenario":"session-handoff","started_at":"2026-12-06T23:00:00+09:00","ends_by":"2026-12-06T23:59:00+09:00"}\n' "${Q}" > .kantoku/auto-fix-running.json

printf '## やってほしいこと\nセッションの名前を後から変えられるようにしたい\n' > "${W}/brief.md"

cat > "${W}/agent.sh" <<EOF
#!/bin/sh
touch "${W}/called"
cat >/dev/null 2>&1
f="${W}/app/daihon/scenarios.md"
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える" }' "\${f}" > "\${f}.tmp" && mv "\${f}.tmp" "\${f}"
exit 0
EOF
mkdir -p "${W}/bin"
printf '#!/bin/sh\ntouch "%s/kantoku-called"\nexit 0\n' "${W}" > "${W}/bin/kantoku"
chmod +x "${W}/agent.sh" "${W}/bin/kantoku"

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${W}/bin:${ROOT}/.tools/bin:${PATH}" \
  sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" </dev/null
code=$?
echo "brief: exit=${code}"

[ "${code}" = "0" ] || ng "sakka brief --json の終了コードが 0 でなく ${code}"
[ -e "${W}/called" ] || ng "代役のエージェントが呼ばれていない（called が無い）"

if jq -e . "${W}/out.json" >/dev/null 2>&1; then
  [ "$(jq -r '.ok' "${W}/out.json")" = "true" ] || ng "out.json の .ok が true でない ($(jq -c '.ok' "${W}/out.json"))"
  jq -e '(.changes // []) | map(select(type == "string" and startswith("+ session-rename"))) | length > 0' "${W}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .changes に + session-rename で始まる要素が無い ($(jq -c '.changes' "${W}/out.json"))"
else
  ng "out.json が JSON として読めない: $(head -c 200 "${W}/out.json" | tr '\n' ' ')"
fi

exit "${fail}"
