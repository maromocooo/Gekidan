#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s3-c3
# def-hash: sha256:4a6295eee18784a2314a1dc39b78345f354370d3840701602152cf4e681c2bf3
# 開発役が 0 でない終了コードで終わったら、数えずにデーモン全体を止める。--resume でまた回る
set -u

ROOT="$(pwd)"
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない"
  exit 77
fi
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT があると kantoku auto-fix の書き換えが受け付けられないので、この環境では確かめられない"
  exit 77
fi

T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

# 準備 A
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

cat > "${T}/fix.sh" <<FIX
#!/bin/sh
echo call >> "${T}/calls"
echo "\${DAIHON_AGENT:-}" >> "${T}/marks"
touch fixed.txt
echo "KANTOKU_SUMMARY: fixed.txt を足した"
FIX
cat > "${T}/noop.sh" <<NOOP
#!/bin/sh
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
NOOP
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

# 偽の開発役 fail.sh
cat > "${T}/fail.sh" <<FAIL
#!/bin/sh
echo call >> "${T}/calls"
echo "network down 9f2" >&2
exit 3
FAIL

ncalls() {
  if [ -f "${T}/calls" ]; then
    wc -l < "${T}/calls" | tr -d ' '
  else
    echo 0
  fi
}

kantoku auto-fix --enable --worker "cmd:sh ${T}/fail.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
while [ "${i}" -lt 30 ]; do
  r="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.stopped.reason // empty' 2>/dev/null)"
  [ "${r}" = "worker_failed" ] && break
  sleep 1
  i=$((i + 1))
done
calls_stopped="$(ncalls)"
sleep 3
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null
calls_st1="$(ncalls)"
cp .kantoku/notifications.jsonl "${T}/notes1.jsonl" 2>/dev/null || : > "${T}/notes1.jsonl"

kantoku auto-fix --resume >"${T}/resume.out" 2>&1
res_code=$?
echo "exit=${res_code}" >> "${T}/resume.out"

i=0
while [ "${i}" -lt 20 ]; do
  [ "$(ncalls)" -ge 2 ] && break
  sleep 1
  i=$((i + 1))
done
calls_end="$(ncalls)"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

reason="$(jq -r '.auto_fix.stopped.reason // empty' "${T}/st1.json" 2>/dev/null)"
[ "${reason}" = "worker_failed" ] || ng "30 秒待っても .auto_fix.stopped.reason が worker_failed にならない（st1.json では ${reason:-なし}）"
detail="$(jq -r '.auto_fix.stopped.detail // empty' "${T}/st1.json" 2>/dev/null)"
case "${detail}" in
  *"network down 9f2"*) ;;
  *) ng "st1.json の .auto_fix.stopped.detail に network down 9f2 が無い（$(printf '%s' "${detail:-なし}" | tr '\n' ' ')）" ;;
esac

f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0] | if . == null then "" else (.failures | tostring) end' "${T}/st1.json" 2>/dev/null)"
[ "${f}" = "0" ] || ng "st1.json で session-handoff の failures が 0 でない（${f:-なし}）"

[ "${calls_stopped}" = "1" ] || ng "止まった時点で \$T/calls が 1 行でない（${calls_stopped} 行）"
[ "${calls_st1}" = "1" ] || ng "止まっているあいだ \$T/calls が 1 行のままでない（st1 の時点で ${calls_st1} 行）"

wf="$(jq -R -r 'fromjson? | select(.data.reason? == "worker_failed") | tojson' "${T}/notes1.jsonl" 2>/dev/null)"
if [ -z "${wf}" ]; then
  ng "notifications.jsonl に data.reason が worker_failed の行が無い"
else
  printf '%s\n' "${wf}" | grep -q 'network down 9f2' || ng "worker_failed の行に network down 9f2 が無い: $(printf '%s' "${wf}" | head -c 300)"
fi

[ "${res_code}" = "0" ] || ng "kantoku auto-fix --resume が exit=${res_code} で終わった: $(tail -n 3 "${T}/resume.out" | tr '\n' ' ')"
[ "${calls_end}" = "2" ] || ng "--resume のあと \$T/calls が 2 行にならない（${calls_end} 行）"

exit "${fail}"
