#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s2-c2
# def-hash: sha256:17e8163d095a59b385d6d4f01fae21c2f04f4b23a7f3a0804fb011ab0c7063e2
# 1 日の本数の上限（runs_per_day=2）に来たら daily_limit で待つ。2 本はどちらも merge_blocked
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
  echo "目印 DAIHON_AGENT があると kantoku fix --enqueue が受け付けられないので、この環境では確かめられない"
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

# runs_per_day を 2 にする
printf '%s\n' '{"runs_per_day":2,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

if ! kantoku fix --enqueue session-start >"${T}/enq.out" 2>&1; then
  echo "NG: kantoku fix --enqueue session-start が失敗した: $(tail -n 3 "${T}/enq.out" | tr '\n' ' ')"
  exit 1
fi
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
while [ "${i}" -lt 50 ]; do
  r="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${r}" = "daily_limit" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

runs="$(jq -r '.auto_fix.runs_today // empty' "${T}/st.json" 2>/dev/null)"
[ "${runs}" = "2" ] || ng "st.json の .auto_fix.runs_today が 2 でない（${runs:-なし}）"
day="$(jq -r '.auto_fix.day // empty' "${T}/st.json" 2>/dev/null)"
today="$(date +%F)"
[ "${day}" = "${today}" ] || ng "st.json の .auto_fix.day が今日（${today}）でない（${day:-なし}）"

reasons=""
scens=""
if [ -f .kantoku/notifications.jsonl ]; then
  reasons="$(jq -R -r 'fromjson? | select(.kind? == "auto_fix") | (.data.reason // "")' .kantoku/notifications.jsonl 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')"
  scens="$(jq -R -r 'fromjson? | select(.kind? == "auto_fix" and .data.reason? == "merge_blocked") | (.data.scenario // "")' .kantoku/notifications.jsonl 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')"
fi
[ "${reasons}" = "merge_blocked merge_blocked daily_limit" ] || ng "auto_fix の知らせの data.reason の並びが merge_blocked merge_blocked daily_limit でない（${reasons:-なし}）"
[ "${scens}" = "session-handoff session-start" ] || ng "merge_blocked の知らせの data.scenario の並びが session-handoff session-start でない（${scens:-なし}）"

for s in session-handoff session-start; do
  f="$(jq -r --arg s "${s}" '[.auto_fix.repos[0].scenarios[]? | select(.scenario == $s) | .failures][0] // empty' "${T}/st.json" 2>/dev/null)"
  [ "${f}" = "1" ] || ng "repos[0].scenarios で ${s} の failures が 1 でない（${f:-なし}）"
done

exit "${fail}"
