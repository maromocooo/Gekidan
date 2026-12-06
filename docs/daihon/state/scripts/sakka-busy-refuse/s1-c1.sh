#!/usr/bin/env bash
# daihon-check: sakka-busy-refuse/s1-c1
# def-hash: sha256:edfa31c69cdf0f41053bec8e9ca7dd4883873f8614716cbcb42eae4b04fd1a2e
# デーモンが修正ループを回している印があるとき、sakka brief --json と sakka write が
# エージェントも kantoku も呼ばずに終了コード 75 で断ることを確かめる。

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
P=""
cleanup() {
  if [ -n "${P}" ]; then
    kill "${P}" 2>/dev/null
    wait "${P}" 2>/dev/null
  fi
  rm -rf "${W}"
}
trap cleanup EXIT

fail=0
ng() {
  echo "NG: $*"
  fail=1
}

cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" && cd "${W}/app" && git init -q && git add -A \
  && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 見本の準備に失敗した"; exit 1; }

sleep 60 >/dev/null 2>&1 </dev/null &
P=$!

mkdir -p .kantoku
printf '{"pid":%s,"scenario":"session-handoff","started_at":"2026-12-06T23:00:00+09:00","ends_by":"2026-12-06T23:59:00+09:00"}\n' "${P}" > .kantoku/auto-fix-running.json

printf '## やってほしいこと\nセッションの名前を後から変えられるようにしたい\n' > "${W}/brief.md"
printf '#!/bin/sh\ntouch "%s/called"\ncat >/dev/null 2>&1\nexit 0\n' "${W}" > "${W}/agent.sh"
mkdir -p "${W}/bin"
printf '#!/bin/sh\ntouch "%s/kantoku-called"\nexit 0\n' "${W}" > "${W}/bin/kantoku"
chmod +x "${W}/agent.sh" "${W}/bin/kantoku"

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${W}/bin:${ROOT}/.tools/bin:${PATH}" \
  sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" </dev/null
code1=$?
echo "brief: exit=${code1}"

SAKKA_AGENT_CMD="sh ${W}/agent.sh" PATH="${W}/bin:${ROOT}/.tools/bin:${PATH}" \
  sakka write --root . > "${W}/write.txt" 2>&1 </dev/null
code2=$?
echo "write: exit=${code2}"

kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

[ "${code1}" = "75" ] || ng "sakka brief --json の終了コードが 75 でなく ${code1}"
[ "${code2}" = "75" ] || ng "sakka write の終了コードが 75 でなく ${code2}"

if jq -e . "${W}/out.json" >/dev/null 2>&1; then
  [ "$(jq -r '.ok' "${W}/out.json")" = "false" ] || ng "out.json の .ok が false でない ($(jq -c '.ok' "${W}/out.json"))"
  [ "$(jq -r '.busy.scenario' "${W}/out.json")" = "session-handoff" ] || ng "out.json の .busy.scenario が session-handoff でない ($(jq -c '.busy.scenario' "${W}/out.json"))"
  jq -r '.busy.ends_by // ""' "${W}/out.json" | grep -q '23:59' || ng "out.json の .busy.ends_by に 23:59 が無い ($(jq -c '.busy.ends_by' "${W}/out.json"))"
else
  ng "out.json が JSON として読めない: $(head -c 200 "${W}/out.json" | tr '\n' ' ')"
fi

grep -q 'session-handoff' "${W}/write.txt" || ng "write.txt に session-handoff が無い"
grep -q '23:59' "${W}/write.txt" || ng "write.txt に 23:59 が無い"

[ ! -e "${W}/called" ] || ng "代役のエージェントが呼ばれた（${W}/called がある）"
[ ! -e "${W}/kantoku-called" ] || ng "kantoku が呼ばれた（${W}/kantoku-called がある）"

bad="$(git status --porcelain | grep -v '^.. \.kantoku/' | grep -v '^$')"
[ -z "${bad}" ] || ng "git status に .kantoku/ 以外の変更がある: $(printf '%s' "${bad}" | tr '\n' ' ')"

count="$(git rev-list --count HEAD 2>/dev/null)"
[ "${count}" = "1" ] || ng "git rev-list --count HEAD が 1 でなく ${count}"

exit "${fail}"
