#!/usr/bin/env bash
# daihon-check: rerun-before-done/s6-c1
# def-hash: sha256:50d4c8b787b07b59925d514f797bf47dae4f5ff5695dde09792d9c15a9ca89d0
# 見本 v2 を一時フォルダに写し、開発役が動き出したら人として daihon check で
# done-notify/s2-c2 を「落ちた」と記録する係を修正ループの外から動かしておく。
# 開発役は人が記録し終えるまで待つだけの偽物で kantoku fix を回し、失格と出さずに
# 「落ちていたチェックが通りました」まで進むこと、done-notify の s2-c2 が
# 「failed human」、session-handoff の s2-c1 が passed であることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }
SAMPLE="${ROOT}/Daihon/examples/sample-project"
[ -x "${SAMPLE}/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli がない" >&2; exit 77; }

mkdir -p "${ROOT}/.tmp"
WORK="$(mktemp -d "${ROOT}/.tmp/verify-rerun-s6c1.XXXXXX")" || exit 77
BG=""
cleanup() {
  if [ -n "${BG}" ]; then
    kill "${BG}" 2>/dev/null
    wait "${BG}" 2>/dev/null
  fi
  rm -rf "${WORK}"
}
trap cleanup EXIT

fail=0

TRY="${WORK}/try-rerun-human"
cp -R "${ROOT}/Daihon/examples/v2" "${TRY}" || exit 77
cd "${TRY}" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77

# 人として記録する係（修正ループの外。開発役の目印のない環境）
(i=0; while [ ! -f worker-started ] && [ "${i}" -lt 60 ]; do sleep 1; i=$((i+1)); done
 daihon check done-notify s2-c2 --fail --reason '本文の文字が小さい' > "${WORK}/human-check.log" 2>&1
 touch human-recorded) &
BG=$!

# 開発役は、人が記録し終えるまで待つだけの偽物
WORKER="${WORK}/try-rerun-human-worker.sh"
printf '%s\n' 'touch worker-started' 'i=0; while [ ! -f human-recorded ] && [ "${i}" -lt 30 ]; do sleep 1; i=$((i+1)); done' > "${WORKER}"
SAMPLE_CLI_FULL=1 PATH="${SAMPLE}:${PATH}" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${WORKER}" >"${WORK}/fix.log" 2>&1

wait "${BG}" 2>/dev/null
BG=""

# 1) 失格と出さない
if grep -q '失格' "${WORK}/fix.log"; then
  echo "kantoku fix が、人の記録のあった試行を失格にした" >&2
  fail=1
fi

# 2) 「落ちていたチェックが通りました」まで進む
if ! grep -q '落ちていたチェックが通りました' "${WORK}/fix.log"; then
  echo "kantoku fix が「落ちていたチェックが通りました」まで進んでいない" >&2
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- kantoku fix の出力の最後 ---" >&2
  tail -n 6 "${WORK}/fix.log" >&2
fi

# 3) 1 つ目の jq は「failed human」
human="$(jq -r '.checks["s2-c2"].result | "\(.state) \(.by)"' daihon/state/scenarios/done-notify.json 2>&1)"
if [ "${human}" != "failed human" ]; then
  echo "done-notify の s2-c2 が「failed human」でない: ${human}" >&2
  echo "--- daihon check の出力 ---" >&2
  cat "${WORK}/human-check.log" >&2
  fail=1
fi

# 4) 2 つ目の jq は passed
state="$(jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json 2>&1)"
if [ "${state}" != "passed" ]; then
  echo "session-handoff の s2-c1 の記録が passed でない: ${state}" >&2
  fail=1
fi

exit "${fail}"
