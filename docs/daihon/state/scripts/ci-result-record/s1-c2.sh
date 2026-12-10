#!/usr/bin/env bash
# daihon-check: ci-result-record/s1-c2
# def-hash: sha256:a8fd476ffd5c3684ea7d2f73c1eb756c7162616aa544b400421b5e65d88367f9
# 形の合わない CI の記録は断られ、ci-runs.json が作られない

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN があるので、この環境では確かめられない" >&2
  exit 77
fi

ROOT="$(pwd)"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" && git init -q && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備 C に失敗した"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}"

fail=0
ng() { echo "NG: $*"; fail=1; }

RUN=https://github.com/example/sample-cli/actions/runs/1001
COMMIT=0123456789abcdef0123456789abcdef01234567

try() {
  label="$1"; shift
  DAIHON_AGENT=ci-test daihon ci record "$@" >"${D}/out-${label}.txt" 2>&1
  c=$?
  if [ "${c}" -eq 0 ]; then
    ng "(${label}) が終了コード 0 で受け付けられた: daihon ci record $*"
  fi
}

try a --run https://example.com/runs/1001 --workflow ci.yml --commit "${COMMIT}" --conclusion success --tests 96,0
try b --run "${RUN}" --workflow ci.yml --commit xyz --conclusion success --tests 96,0
try c --run "${RUN}" --workflow ci.yml --commit "${COMMIT}" --conclusion success --tests 96
try d --run "${RUN}" --workflow ci.yml --commit "${COMMIT}" --conclusion success --tests 95,1

if [ -e daihon/state/ci-runs.json ]; then
  ng "4 つのあとに daihon/state/ci-runs.json がある"
fi

exit "${fail}"
