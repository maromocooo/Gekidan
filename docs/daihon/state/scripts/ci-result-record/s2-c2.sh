#!/usr/bin/env bash
# daihon-check: ci-result-record/s2-c2
# def-hash: sha256:b714352227deaba8eeeeb850b3ac557ab4817955cd57deb12b114339c55345fd
# 中から呼ばれた印 GEKIDAN_INSIDE_RUN があるとき、CI の記録（ci record と check spike --ci-run）が
# GEKIDAN_INSIDE_RUN の語を含む理由で断られ、daihon/state/ の下が何も変わらないことを確かめる。

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が付いているので、この環境では確かめられない" >&2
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

cp -R daihon/state "${D}/state-before" || { echo "NG: daihon/state/ を写せない"; exit 1; }
: > "${D}/inside.txt"

fail=0
ng() { echo "NG: $*"; fail=1; }

DAIHON_AGENT=ci-test GEKIDAN_INSIDE_RUN=ci-test-inside daihon ci record \
  --run https://github.com/example/sample-cli/actions/runs/1001 --workflow ci.yml \
  --commit 0123456789abcdef0123456789abcdef01234567 --conclusion success --tests 96,0 \
  >> "${D}/inside.txt" 2>&1
exit1=$?
echo "exit1=${exit1}"

DAIHON_AGENT=ci-test GEKIDAN_INSIDE_RUN=ci-test-inside daihon check spike notify-permission --go \
  --reason "CI の run で確かめた" \
  --ci-run https://github.com/example/sample-cli/actions/runs/1001 \
  --commit 0123456789abcdef0123456789abcdef01234567 --tests 96,0 \
  >> "${D}/inside.txt" 2>&1
exit2=$?
echo "exit2=${exit2}"

cat "${D}/inside.txt"

if [ "${exit1}" -eq 0 ]; then
  ng "中から呼ばれた印つきの ci record が終了コード 0 で終わった"
fi
if [ "${exit2}" -eq 0 ]; then
  ng "中から呼ばれた印つきの check spike notify-permission --ci-run が終了コード 0 で終わった"
fi
if ! grep -q 'GEKIDAN_INSIDE_RUN' "${D}/inside.txt"; then
  ng "inside.txt に GEKIDAN_INSIDE_RUN を含む行が無い: $(head -n 1 "${D}/inside.txt")"
fi
if ! diff -r "${D}/state-before" daihon/state > "${D}/diff.txt" 2>&1; then
  ng "daihon/state/ の下が変わった: $(head -n 1 "${D}/diff.txt")"
fi

exit "${fail}"
