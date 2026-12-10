#!/usr/bin/env bash
# daihon-check: ci-result-record/s2-c3
# def-hash: sha256:6dd623358b9085f803da4557868cae8e94a2506cd4fbfc707fba33fa6d15d410
# 目印も中から呼ばれた印も無い人が daihon ci record を打つと、actor が owner、by が ci で残ることを確かめる。

if [ -n "${DAIHON_AGENT:-}" ] || [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "DAIHON_AGENT か GEKIDAN_INSIDE_RUN が付いているので、この環境では確かめられない" >&2
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので、この環境では確かめられない" >&2
  exit 77
fi

ROOT="$(pwd)"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

# 準備 C
cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" && git init -q && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備 C に失敗した"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}"

fail=0
ng() { echo "NG: $*"; fail=1; }

RUN=https://github.com/example/sample-cli/actions/runs/1001
daihon ci record --run "${RUN}" --workflow ci.yml --commit 0123456789abcdef0123456789abcdef01234567 --conclusion success --tests 96,0 >"${D}/rec.txt" 2>&1
code=$?
[ "${code}" -eq 0 ] || ng "印なしの ci record の終了コードが ${code}: $(head -n 1 "${D}/rec.txt")"

daihon ci list --json >"${D}/list.json" 2>"${D}/list.err"
if jq -e 'type == "array"' "${D}/list.json" >/dev/null 2>&1; then
  if jq -e --arg u "${RUN}" '[.[] | select(.run_url == $u)] | length >= 1' "${D}/list.json" >/dev/null; then
    actor=$(jq -r --arg u "${RUN}" '[.[] | select(.run_url == $u)][0].actor' "${D}/list.json")
    by=$(jq -r --arg u "${RUN}" '[.[] | select(.run_url == $u)][0].by' "${D}/list.json")
    [ "${actor}" = owner ] || ng "記録の actor が owner でない（${actor}）"
    [ "${by}" = ci ] || ng "記録の by が ci でない（${by}）"
  else
    ng "ci list --json に runs/1001 の記録が無い"
  fi
else
  ng "ci list --json が配列を出さない: $(head -n 1 "${D}/list.err")"
fi

exit "${fail}"
