#!/usr/bin/env bash
# daihon-check: ci-result-record/s2-c1
# def-hash: sha256:c38a2ad7e77c3bed23cd0e2b16134ceafd29fd4d04f09b77a521859842790fa9
# 先行調査の結果を CI の記録（by: ci）として残し、--ci-run の無い記録は目印つきで断られることを確かめる。

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が付いているので、この環境では確かめられない" >&2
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
cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${D}/app" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}"

GITDIR="$(git rev-parse --absolute-git-dir)"
LOG="${GITDIR}/daihon/human-records.log"
count_lines() {
  if [ -f "${LOG}" ]; then wc -l < "${LOG}" | tr -d ' '; else echo 0; fi
}
before="$(count_lines)"

fail=0
ng() { echo "NG: $*"; fail=1; }

DAIHON_AGENT=ci-test daihon check spike notify-permission --go --reason "CI の run で確かめた" \
  --ci-run https://github.com/example/sample-cli/actions/runs/1001 \
  --commit 0123456789abcdef0123456789abcdef01234567 --tests 96,0 > "${D}/out1.txt" 2>&1
exit1=$?
echo "exit1=${exit1}"
DAIHON_AGENT=ci-test daihon check spike global-hotkey --go --reason x > "${D}/out2.txt" 2>&1
exit2=$?
echo "exit2=${exit2}"

if [ "${exit1}" -ne 0 ]; then
  ng "notify-permission の CI の記録が終了コード ${exit1} で終わった: $(head -n 1 "${D}/out1.txt")"
fi

J="daihon/state/spikes/notify-permission.json"
if [ ! -f "${J}" ]; then
  ng "${J} が無い"
else
  jq '{result, by, actor, evidence, last: .history[-1].result}' "${J}" > "${D}/j.json" 2>&1 || ng "${J} を jq で読めない"
  chk() {
    # 1 つめ: jq の式、2 つめ: 期待の値、3 つめ: 説明
    got="$(jq -r "${1}" "${D}/j.json" 2>/dev/null)"
    [ "${got}" = "${2}" ] || ng "${3} が「${2}」でなく「${got}」"
  }
  chk '.result' 'go' 'result'
  chk '.by' 'ci' 'by'
  chk '.actor' 'ci-test' 'actor'
  chk '.evidence.run_url' 'https://github.com/example/sample-cli/actions/runs/1001' 'evidence.run_url'
  chk '.evidence.commit' '0123456789abcdef0123456789abcdef01234567' 'evidence.commit'
  chk '.evidence.run_checked' 'false' 'evidence.run_checked'
  chk '.evidence.summary' 'CI の run で確かめた' 'evidence.summary'
  chk '.last' 'conditional' 'history の最後の result'
  # tests は通過 96・失敗 0（[96,0] でも {passed,failed} 形でもよい）
  tests_ok="$(jq -r '.evidence.tests as $t
    | if ($t|type) == "array" then ($t[0] == 96 and $t[1] == 0)
      elif ($t|type) == "object" then
        ((($t.passed // $t.pass // $t.ok) == 96) and (($t.failed // $t.fail // $t.ng) == 0))
      elif ($t|type) == "string" then ($t|gsub(" ";"")) == "96,0"
      else false end' "${D}/j.json" 2>/dev/null)"
  [ "${tests_ok}" = "true" ] || ng "evidence.tests が通過 96・失敗 0 でない: $(jq -c '.evidence.tests' "${D}/j.json" 2>/dev/null)"
fi

if [ "${exit2}" -eq 0 ]; then
  ng "--ci-run の無い global-hotkey の記録が目印つきで終了コード 0 になった"
fi
if [ -e "daihon/state/spikes/global-hotkey.json" ]; then
  ng "daihon/state/spikes/global-hotkey.json ができている"
fi

daihon validate > "${D}/val.txt" 2>&1
cat "${D}/val.txt"
if grep -q 'エラー 0 件' "${D}/val.txt"; then
  :
else
  ng "daihon validate のエラーが 0 件でない: $(grep -m1 -E 'エラー|error' "${D}/val.txt")"
fi

after="$(count_lines)"
if [ "${after}" != "${before}" ]; then
  ng "human-records.log の行数が ${before} から ${after} に変わった"
fi

exit "${fail}"
