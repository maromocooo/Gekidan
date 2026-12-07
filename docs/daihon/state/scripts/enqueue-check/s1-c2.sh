#!/usr/bin/env bash
# daihon-check: enqueue-check/s1-c2
# def-hash: sha256:111e2d65997b50b699af2ef0488f731d0148c6cf07d854f09694e6dde670fea6
# 入れられないシナリオ 5 つで、--enqueue --check --json の答えが --enqueue --json の断り方と同じかを確かめる。
set -u

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT がある環境では、目印の無いシェルが要るこのチェックは実行できない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/kantoku" ]; then
  echo "kantoku の実行ファイルが .tools/bin に無い"
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無い"
  exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本 Daihon/examples/v2 を写せない"; exit 1; }
cd "${D}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写した見本で git commit できない"; exit 1; }

export PATH="${ROOT}/.tools/bin:${PATH}"
fail=0

for s in session-archive hotkey-resume session-handoff done-notify cloud-sync; do
  kantoku fix --enqueue "${s}" --check --json > "${D}/c-${s}.json"
  cc=$?
  echo "${s}: check=${cc}"
  kantoku fix --enqueue "${s}" --json > "${D}/e-${s}.json"
  ec=$?
  echo "${s}: enqueue=${ec}"

  if [ "${cc}" = "0" ]; then
    echo "NG: ${s} の check= が 0 だった"
    fail=1
  fi
  if [ "${cc}" != "${ec}" ]; then
    echo "NG: ${s} の check=${cc} と enqueue=${ec} が違う"
    fail=1
  fi

  outcome="$(jq -r '.outcome' "${D}/c-${s}.json" 2>/dev/null)"
  if [ "${outcome}" != "refused" ]; then
    echo "NG: c-${s}.json の .outcome が refused でない（${outcome}）"
    fail=1
  fi

  cr="$(jq -cS '.reasons' "${D}/c-${s}.json" 2>/dev/null)"
  er="$(jq -cS '.reasons' "${D}/e-${s}.json" 2>/dev/null)"
  if [ -z "${cr}" ] || [ "${cr}" = "null" ] || [ "${cr}" != "${er}" ]; then
    echo "NG: c-${s}.json と e-${s}.json の .reasons が違う（check=${cr} / enqueue=${er}）"
    fail=1
  fi
done

hr="$(jq -c '.reasons' "${D}/c-session-handoff.json" 2>/dev/null)"
echo "session-handoff reasons: ${hr}"
for w in session-start two-machine-dev; do
  if ! printf '%s\n' "${hr}" | grep -q -- "${w}"; then
    echo "NG: c-session-handoff.json の .reasons に ${w} が無い"
    fail=1
  fi
done

if [ -e "daihon/state/fix-queue.json" ]; then
  echo "NG: daihon/state/fix-queue.json ができている"
  fail=1
fi

exit "${fail}"
