#!/usr/bin/env bash
# daihon-check: judge-select/s1-c1
# def-hash: sha256:a1f367e5a42ce56c10fe92ef98db4d867d9b349617a892d04b035e8e41564b5a
# 判定モデルが選ぶ: スクリプトのある s1-c1/s1-c2 は passed、s2-c1 は kept（via: judge）、model_calls は 0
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
  d="$(mktemp -d "${base}/judge-select-s1c1.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

w="${d}/try-judge-select"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || { echo "NG: 写した先に入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

out="${d}/out.json"
KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json >"${out}" 2>"${d}/err.txt"
code=$?

if ! jq -e . "${out}" >/dev/null 2>&1; then
  echo "NG: kantoku watch の出力が JSON でない（終了コード ${code}）"; exit 1
fi

fail=0
res() { jq -r --arg c "$1" '[.checks[] | select(.scenario=="session-start" and .check==$c)][0] // empty | "\(.result) \(.via)"' "${out}"; }

for c in s1-c1 s1-c2; do
  r="$(res "${c}")"
  if [ "${r}" != "passed script" ]; then
    echo "NG: ${c} がスクリプトで passed になっていない（result via = ${r:-なし}）"; fail=1
  fi
done

r="$(res s2-c1)"
if [ "${r}" != "kept judge" ]; then
  echo "NG: s2-c1 が判定モデルの判断で kept になっていない（result via = ${r:-なし}）"; fail=1
fi

mc="$(jq -r '.model_calls' "${out}")"
if [ "${mc}" != "0" ]; then
  echo "NG: model_calls が 0 でない（${mc}）"; fail=1
fi

exit "${fail}"
