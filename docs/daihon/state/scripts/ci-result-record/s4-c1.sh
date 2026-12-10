#!/usr/bin/env bash
# daihon-check: ci-result-record/s4-c1
# def-hash: sha256:9f0c0d7791836ad2ec73535b76a300135e176ebea89d696b6e1f6ae961024b21
# daihon spec に ci-runs.json と run_checked が載り、run_url の無い by: ci の記録が V2-STATE-RECORD になることを確かめる。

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
export PATH="${ROOT}/.tools/bin:${PATH}"

fail=0
ng() { echo "NG: $*"; fail=1; }

daihon spec > "${D}/spec.txt" 2>"${D}/spec.err"
spec_exit=$?
echo "spec_exit=${spec_exit}"

# 準備 C
cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${D}/app" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

DAIHON_AGENT=ci-test daihon check spike notify-permission --go --reason "CI の run で確かめた" \
  --ci-run https://github.com/example/sample-cli/actions/runs/1001 \
  --commit 0123456789abcdef0123456789abcdef01234567 --tests 96,0 > "${D}/rec.txt" 2>&1
echo "record_exit=$? $(head -n 1 "${D}/rec.txt")"

J="daihon/state/spikes/notify-permission.json"
jq 'del(.evidence.run_url)' "${J}" > "${D}/x.json" && cp "${D}/x.json" "${J}" || ng "${J} から run_url を消せない"

daihon validate > "${D}/val.txt" 2>&1
vexit=$?
echo "exit=${vexit}"
cat "${D}/val.txt"

grep -q 'ci-runs.json' "${D}/spec.txt" || ng "daihon spec の出力に ci-runs.json が無い"
grep -q 'run_checked' "${D}/spec.txt" || ng "daihon spec の出力に run_checked が無い"
[ "${vexit}" -eq 1 ] || ng "run_url を消したあとの daihon validate の終了コードが 1 でなく ${vexit}"
grep 'V2-STATE-RECORD' "${D}/val.txt" | grep -q 'notify-permission' \
  || ng "val.txt に V2-STATE-RECORD と notify-permission を含む行が無い"

exit "${fail}"
