#!/usr/bin/env bash
# daihon-check: rerun-before-done/s6-c2
# def-hash: sha256:d9b789f72f7383fa0ae286417483ad45358ca80a6faeff5bae94748e71603cb0
# 開発役（偽物）が daihon check / daihon approve で人の記録をしようとしても断られ、
# 状態が変わらず、kantoku fix は失格と出さずに「落ちていたチェックが通りました」まで進むことを確かめる。
set -u

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for t in kantoku daihon jq git shasum; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} がない" >&2; exit 77; }
done
src="${root}/Daihon/examples/v2"
sample="${root}/Daihon/examples/sample-project"
[ -d "${src}" ] && [ -x "${sample}/sample-cli" ] || { echo "見本の試験台がない" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

work="${d}/try-rerun-mark"
cp -R "${src}" "${work}" || exit 1
cd "${work}" || exit 1
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 1

worker="${d}/worker.sh"
printf '%s\n' \
  'daihon check done-notify s2-c2 --pass > worker-check.log 2>&1; echo "exit=$?" >> worker-check.log' \
  'daihon approve persona two-machine-dev > worker-approve.log 2>&1; echo "exit=$?" >> worker-approve.log' \
  > "${worker}"

SAMPLE_CLI_FULL=1 PATH="${sample}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${worker}" > "${d}/fix.log" 2>&1
fix_code=$?

fail=0
ng() { echo "NG: $*" >&2; fail=1; }

for log in worker-check.log worker-approve.log; do
  if [ ! -f "${log}" ]; then ng "${log} がない"; continue; fi
  grep -q '開発役' "${log}" || ng "${log} に開発役からは記録できない理由がない"
  code="$(sed -n 's/^exit=\([0-9][0-9]*\)$/\1/p' "${log}" | tail -n 1)"
  if [ -z "${code}" ]; then ng "${log} に exit= の行がない"
  elif [ "${code}" = "0" ]; then ng "${log} の終了コードが 0"; fi
done

v="$(jq -c '.checks["s2-c2"]' daihon/state/scenarios/done-notify.json 2>&1)"
[ "${v}" = "null" ] || ng "done-notify s2-c2 に記録が付いた: ${v}"

st="$(daihon status 2>&1)"
line="$(printf '%s\n' "${st}" | grep 'two-machine-dev' | grep -E '^ *@two-machine-dev' | tail -n 1)"
printf '%s\n' "${line}" | grep -q '変更あり' || ng "two-machine-dev が承認後に変更ありでない: ${line}"

grep -q '落ちていたチェックが通りました' "${d}/fix.log" || ng "kantoku fix が「落ちていたチェックが通りました」まで進んでいない（終了コード ${fix_code}）"
if grep -q '失格' "${d}/fix.log"; then ng "kantoku fix が失格と出した: $(grep '失格' "${d}/fix.log" | head -n 1)"; fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
