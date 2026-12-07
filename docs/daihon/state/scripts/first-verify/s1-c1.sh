#!/usr/bin/env bash
# daihon-check: first-verify/s1-c1
# def-hash: sha256:a4330d033f74aca279499ee125b061c493c76a382743accb6c8befcec01ce7a5
# 強いモデルがないとき、スクリプトのない s2-c2 が needs_model になり、model_calls が 0、s2-c2.sh ができないことを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
src="${HOME}/Gekidan/Daihon/examples/v2"
sp="${HOME}/Gekidan/Daihon/examples/sample-project"

if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if ! command -v jq >/dev/null 2>&1; then echo "jq が見つからない"; exit 77; fi
if [ ! -d "${src}" ] || [ ! -d "${sp}" ]; then echo "試験台（Daihon/examples）が見つからない"; exit 77; fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-first"

cp -R "${src}" "${w}" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${w}" || exit 1
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha と sample-cli init beta を実行し、sample-cli list を実行する → alpha と beta が 1 行ずつ出る' >> daihon/scenarios/session-start.md
git init -q && git add -A \
  && git -c user.name=test -c user.email=test@example.invalid commit -qm base \
  || { echo "NG: 試験台の git 準備に失敗した"; exit 1; }

out="$(KANTOKU_STRONG_MODEL=none PATH="${sp}:${PATH}" kantoku watch --root . --once --scenario session-start --force --json 2>"${d}/err")"
code=$?
json="$(printf '%s\n' "${out}" | grep '^{' | tail -n 1)"
if [ -z "${json}" ]; then
  echo "NG: kantoku watch の JSON 出力がない（終了コード ${code}）: $(tail -n 3 "${d}/err" | tr '\n' ' ')"
  exit 1
fi

res="$(printf '%s' "${json}" | jq -r '[.checks[]? | select(.scenario=="session-start" and .check=="s2-c2") | .result] | first // ""')"
if [ "${res}" != "needs_model" ]; then
  echo "NG: s2-c2 の結果が needs_model でない（${res}）"
  exit 1
fi
summ="$(printf '%s' "${json}" | jq -r '[.checks[]? | select(.scenario=="session-start" and .check=="s2-c2") | .summary] | first // ""')"
case "${summ}" in
  *再実行用スクリプトがなく*強いモデルが設定されていない*) : ;;
  *) echo "NG: s2-c2 の理由が『再実行用スクリプトがなく、強いモデルが設定されていない』でない（${summ}）"; exit 1 ;;
esac

mc="$(printf '%s' "${json}" | jq -r '.model_calls // .report.verify.model_calls // "missing"')"
if [ "${mc}" != "0" ]; then
  echo "NG: model_calls が 0 でない（${mc}）"
  exit 1
fi

lsout="$(ls daihon/state/scripts/session-start 2>&1)"
if printf '%s\n' "${lsout}" | grep -qx 's2-c2.sh'; then
  echo "NG: ls の出力に s2-c2.sh がある"
  exit 1
fi

echo "s2-c2: needs_model（${summ}）、model_calls=0、s2-c2.sh なし"
exit 0
