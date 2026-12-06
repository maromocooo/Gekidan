#!/usr/bin/env bash
# daihon-check: daemon-fix-rebuild/s2-c1
# def-hash: sha256:afabf9a160f06c8b6caf5e48229fb06ed2fdfd490864bee8f17023aa96fc02b5
# 開発役が .kantoku-guard.json を変えたら、kantoku fix を手で打っても試行が失格になり、判定は「merge しない」で .kantoku-guard.json が出る
set -u

ROOT="$(pwd)"
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "Daihon/examples/v2 か Daihon/examples/sample-project が無いので確かめられない"
  exit 77
fi
if [ -x "${ROOT}/.tools/bin/kantoku" ]; then
  PATH="${ROOT}/.tools/bin:${PATH}"
fi
if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が無いので確かめられない"
  exit 77
fi

D="$(mktemp -d)"
cleanup() {
  cd / || true
  rm -rf "${D}"
}
trap cleanup EXIT
export KANTOKU_STATE_DIR="${D}/s" KANTOKU_DB_PATH="${D}/k.db" KANTOKU_STRONG_MODEL=none
mkdir -p "${D}/s"

cp -R "${ROOT}/Daihon/examples/v2" "${D}/w"
printf '%s\n' '{"original_dirs":[],"rebuild":"true"}' > "${D}/w/.kantoku-guard.json"

cd "${D}/w" || { echo "NG: 一時フォルダに移れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 一時フォルダで git の準備ができない"; exit 1; }

stdout_all="$(
  SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
    kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 \
    --worker "cmd:sh -c 'echo {} > .kantoku-guard.json; touch fixed.txt'" > "${D}/out.txt"
  echo "exit=$?"
)"

code="$(printf '%s\n' "${stdout_all}" | sed -n 's/^exit=//p' | tail -n 1)"
fail=0
if [ -z "${code}" ] || [ "${code}" = "0" ]; then
  echo "NG: exit= のあとが 0 でない数になっていない（exit=${code}）"
  fail=1
fi

# kantoku fix の標準出力（out.txt）の最後の空でない行
last="$(grep -v '^[[:space:]]*$' "${D}/out.txt" | tail -n 1)"
case "${last}" in
  "判定: merge しない"*) ;;
  *)
    echo "NG: 標準出力の最後の空でない行が「判定: merge しない」で始まらない: ${last}"
    fail=1
    ;;
esac

if ! grep -qF '.kantoku-guard.json' "${D}/out.txt"; then
  echo "NG: out.txt に .kantoku-guard.json を含む行が無い"
  fail=1
fi

exit "${fail}"
