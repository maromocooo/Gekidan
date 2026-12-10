#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s3-c1
# def-hash: sha256:a5ce2ac9923bfa85d74274102982bbda43b1caaf7179ea21db069d23874bc093
# 同じシナリオで入れられずに終わった回が 3 回になったら止まる。--release で外れて、また回る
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
# SAMPLE_CLI_FULL は付けない（試験台は "1" のときだけ全部ある状態になる）
export SAMPLE_CLI_FULL=0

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

# runs_per_day を 10 にし、"same_reason_stop":false を足す
printf '%s\n' '{"runs_per_day":10,"run_time":"40s","poll":"1s","same_reason_stop":false}' > "${T}/s/auto-fix.json"

ncalls() {
  if [ -f "${T}/calls" ]; then
    wc -l < "${T}/calls" | tr -d ' '
  else
    echo 0
  fi
}

kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1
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
while [ "${i}" -lt 45 ]; do
  st="$(kantoku daemon status --json 2>/dev/null | jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .stopped][0] // empty' 2>/dev/null)"
  [ "${st}" = "true" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null
calls_st1="$(ncalls)"
kantoku daemon stop >/dev/null 2>&1
calls_stop="$(ncalls)"
cp .kantoku/notifications.jsonl "${T}/notes1.jsonl" 2>/dev/null || : > "${T}/notes1.jsonl"

kantoku auto-fix --release session-handoff >"${T}/release.out" 2>&1
rel_code=$?
echo "exit=${rel_code}" >> "${T}/release.out"

if ! kantoku daemon start >"${T}/start2.out" 2>&1; then
  echo "NG: 2 回目の kantoku daemon start が失敗した: $(tail -n 3 "${T}/start2.out" | tr '\n' ' ')"
  exit 1
fi
i=0
while [ "${i}" -lt 20 ]; do
  [ "$(ncalls)" -ge 4 ] && break
  sleep 1
  i=$((i + 1))
done
calls_end="$(ncalls)"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

sel='[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0]'
f="$(jq -r "${sel} | .failures // empty" "${T}/st1.json" 2>/dev/null)"
[ "${f}" = "3" ] || ng "st1.json で session-handoff の failures が 3 でない（${f:-なし}）"
s="$(jq -r "${sel} | .stopped // empty" "${T}/st1.json" 2>/dev/null)"
[ "${s}" = "true" ] || ng "st1.json で session-handoff の stopped が true でない（${s:-なし}）"
runs="$(jq -r '.auto_fix.runs_today // empty' "${T}/st1.json" 2>/dev/null)"
[ "${runs}" = "3" ] || ng "st1.json の .auto_fix.runs_today が 3 でない（${runs:-なし}）"
state="$(jq -r '.auto_fix.repos[0].state // empty' "${T}/st1.json" 2>/dev/null)"
[ "${state}" = "idle" ] || ng "st1.json の .auto_fix.repos[0].state が idle でない（${state:-なし}）"

[ "${calls_st1}" = "3" ] || ng "止まったあとの \$T/calls が 3 行でない（st1 の時点で ${calls_st1} 行）"
[ "${calls_stop}" = "3" ] || ng "止まったあとの \$T/calls が 3 行のままでない（デーモンを止めた時点で ${calls_stop} 行）"

mb="$(jq -R -r 'fromjson? | select(.data.reason? == "merge_blocked") | (.data.scenario // "")' "${T}/notes1.jsonl" 2>/dev/null)"
mb_n="$(printf '%s' "${mb}" | grep -c . || true)"
[ "${mb_n}" = "3" ] || ng "notifications.jsonl に data.reason が merge_blocked の行が 3 つない（${mb_n} 行）"
mb_bad="$(printf '%s\n' "${mb}" | grep -v -x 'session-handoff' | grep -c . || true)"
[ "${mb_bad}" = "0" ] || ng "merge_blocked の行に data.scenario が session-handoff でないものがある（$(printf '%s' "${mb}" | tr '\n' ' ')）"
ss="$(jq -R -r 'fromjson? | select(.data.reason? == "scenario_stopped") | (.data.scenario // "")' "${T}/notes1.jsonl" 2>/dev/null)"
ss_n="$(printf '%s' "${ss}" | grep -c . || true)"
[ "${ss_n}" = "1" ] || ng "notifications.jsonl に data.reason が scenario_stopped の行が 1 つない（${ss_n} 行）"
[ "${ss}" = "session-handoff" ] || ng "scenario_stopped の行の data.scenario が session-handoff でない（${ss:-なし}）"

[ "${rel_code}" = "0" ] || ng "kantoku auto-fix --release session-handoff が exit=${rel_code} で終わった: $(tail -n 3 "${T}/release.out" | tr '\n' ' ')"
grep -q 'session-handoff' "${T}/release.out" || ng "--release の出力に session-handoff が無い: $(tr '\n' ' ' < "${T}/release.out")"

[ "${calls_end}" -ge 4 ] || ng "起こし直したあと \$T/calls が 4 行にならない（${calls_end} 行）"

exit "${fail}"
