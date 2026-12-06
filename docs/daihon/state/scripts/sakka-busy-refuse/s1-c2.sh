#!/usr/bin/env bash
# daihon-check: sakka-busy-refuse/s1-c2
# def-hash: sha256:71cb1a8412e81f22546a4efa7de372318bb9a0ad6fbe948e277e8de8aca23bea
# デーモンが修正ループを回している印があっても、読むだけのコマンド
# （sakka summary・sakka sessions --json・sakka validate）は終了コード 0 で動くことを確かめる。

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、目印の無いシェルが要るこのチェックを実行できない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: ${ROOT}/.tools/bin/sakka が無い"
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

fail=0
ng() {
  echo "NG: $*"
  fail=1
}

# s1-c1 と同じ準備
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

# 印のファイルはそのままで、読むだけのコマンドを打つ
PATH="${W}/bin:${ROOT}/.tools/bin:${PATH}" sakka summary --root . > "${W}/summary.txt" 2>&1 </dev/null
code1=$?
echo "summary: exit=${code1}"

PATH="${W}/bin:${ROOT}/.tools/bin:${PATH}" sakka sessions --json --root . > "${W}/sessions.json" 2>"${W}/sessions.err" </dev/null
code2=$?
echo "sessions: exit=${code2}"

PATH="${W}/bin:${ROOT}/.tools/bin:${PATH}" sakka validate --root . > "${W}/validate.txt" 2>&1 </dev/null
code3=$?
echo "validate: exit=${code3}"

kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

[ "${code1}" = "0" ] || ng "sakka summary の終了コードが 0 でなく ${code1}: $(head -c 200 "${W}/summary.txt" | tr '\n' ' ')"
[ "${code2}" = "0" ] || ng "sakka sessions --json の終了コードが 0 でなく ${code2}: $(head -c 200 "${W}/sessions.err" | tr '\n' ' ')"
[ "${code3}" = "0" ] || ng "sakka validate の終了コードが 0 でなく ${code3}: $(head -c 200 "${W}/validate.txt" | tr '\n' ' ')"

exit "${fail}"
