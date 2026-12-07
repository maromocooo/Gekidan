#!/usr/bin/env bash
# daihon-check: judge-select/s1-c2
# def-hash: sha256:edc695a3bc604d8ba95b55f851bf9675fb0c36d79fb0a9efeb5f9fb22204b937
# 判定モデルを off にすると、s2-c1 は「判定が決められず、強いモデルが要る」で needs_model、model_calls は 0 のまま
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからない"; exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからない"; exit 77
fi
src="${HOME}/Gekidan/Daihon/examples/v2"
sample="${HOME}/Gekidan/Daihon/examples/sample-project"
if [ ! -d "${src}" ] || [ ! -d "${sample}" ]; then
  echo "Daihon の見本が見つからない"; exit 77
fi

base="${HOME}/Gekidan/.tmp"
if [ -d "${base}" ]; then
  d="$(mktemp -d "${base}/judge-select-s1c2.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

# s1-c1 と同じ準備（見本を写して git にする）と、1 回目の見張り
w="${d}/try-judge-select"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || { echo "NG: 写した先に入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }
KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json >"${d}/out1.json" 2>"${d}/err1.txt"

# このチェックの操作
if ! kantoku judge --root . --use off >"${d}/judge.txt" 2>&1; then
  echo "NG: kantoku judge --use off が失敗した（$(head -n 1 "${d}/judge.txt")）"; exit 1
fi

out="${d}/out.json"
KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json >"${out}" 2>"${d}/err.txt"
code=$?

if ! jq -e . "${out}" >/dev/null 2>&1; then
  echo "NG: kantoku watch の出力が JSON でない（終了コード ${code}）"; exit 1
fi

fail=0
row="$(jq -c '[.checks[] | select(.scenario=="session-start" and .check=="s2-c1")][0] // empty' "${out}")"
if [ -z "${row}" ]; then
  echo "NG: s2-c1 が出力にない"; exit 1
fi

result="$(printf '%s' "${row}" | jq -r '.result')"
if [ "${result}" != "needs_model" ]; then
  echo "NG: s2-c1 が needs_model になっていない（result = ${result}）"; fail=1
fi

summary="$(printf '%s' "${row}" | jq -r '.summary // ""')"
case "${summary}" in
  *判定が決められず*強いモデルが要る*) ;;
  *) echo "NG: s2-c1 の理由が「判定が決められず、強いモデルが要る」になっていない（summary = ${summary}）"; fail=1 ;;
esac

mc="$(jq -r '.model_calls' "${out}")"
if [ "${mc}" != "0" ]; then
  echo "NG: model_calls が 0 でない（${mc}）"; fail=1
fi

exit "${fail}"
