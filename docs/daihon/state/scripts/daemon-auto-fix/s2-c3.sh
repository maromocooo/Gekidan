#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s2-c3
# def-hash: sha256:81cfd1f04619ee0d4a3552ba1db8caa6df62d3db165660438a0b98b117cf107c
# run_time を超えた回は開発役ごと止めて run_time で知らせ、daemon stop は回している開発役も止める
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

T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  if [ -f "${T}/worker.pids" ]; then
    while read -r p; do
      [ -n "${p}" ] && kill "${p}" 2>/dev/null
    done < "${T}/worker.pids"
  fi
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
printf '%s\n' '{"runs_per_day":5,"run_time":"3s","poll":"1s"}' > "${T}/s/auto-fix.json"

# 遅い偽の開発役
cat > "${T}/slow.sh" <<SLOW
#!/bin/sh
echo \$\$ >> "${T}/worker.pids"
sleep 30
touch fixed.txt
SLOW

kantoku auto-fix --enable --worker "cmd:sh ${T}/slow.sh" --max-retries 1 >"${T}/enable.out" 2>&1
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
while [ "${i}" -lt 300 ]; do
  [ -s "${T}/worker.pids" ] && break
  sleep 0.1
  i=$((i + 1))
done
if [ ! -s "${T}/worker.pids" ]; then
  echo "NG: 30 秒待っても worker.pids ができない（開発役が始まらない）"
  exit 1
fi
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null
cat .kantoku/auto-fix-running.json > "${T}/run.json" 2>/dev/null

fail=0
ng() { echo "NG: $*"; fail=1; }

count_rt() {
  if [ -f .kantoku/notifications.jsonl ]; then
    jq -R -c 'fromjson? | select(.data.reason? == "run_time")' .kantoku/notifications.jsonl 2>/dev/null | wc -l | tr -d ' '
  else
    echo 0
  fi
}
i=0
while [ "${i}" -lt 200 ]; do
  [ "$(count_rt)" -ge 1 ] 2>/dev/null && break
  sleep 0.1
  i=$((i + 1))
done
p1="$(sed -n 1p "${T}/worker.pids")"
kill -0 "${p1}" 2>/dev/null
alive=$?
echo "alive=${alive}"

i=0
while [ "${i}" -lt 150 ]; do
  [ -n "$(sed -n 2p "${T}/worker.pids")" ] && break
  sleep 0.1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1
sleep 1
p2="$(sed -n 2p "${T}/worker.pids")"
alive2=1
if [ -n "${p2}" ]; then
  kill -0 "${p2}" 2>/dev/null
  alive2=$?
fi
echo "alive2=${alive2}"
ls .kantoku > "${T}/ls.out" 2>&1

# st1.json
s_state="$(jq -r '.auto_fix.repos[0].state // empty' "${T}/st1.json" 2>/dev/null)"
[ "${s_state}" = "running" ] || ng "st1.json の repos[0].state が running でない（${s_state}）"
s_scn="$(jq -r '.auto_fix.repos[0].running.scenario // empty' "${T}/st1.json" 2>/dev/null)"
[ "${s_scn}" = "session-handoff" ] || ng "st1.json の repos[0].running.scenario が session-handoff でない（${s_scn}）"
s_ends="$(jq -r '.auto_fix.repos[0].running.ends_by // empty' "${T}/st1.json" 2>/dev/null)"
[ -n "${s_ends}" ] || ng "st1.json の repos[0].running.ends_by が無い"

# run.json
for k in pid started_at ends_by; do
  v="$(jq -r --arg k "${k}" '.[$k] // empty' "${T}/run.json" 2>/dev/null)"
  [ -n "${v}" ] || ng "run.json に ${k} が無い"
done
r_scn="$(jq -r '.scenario // empty' "${T}/run.json" 2>/dev/null)"
[ "${r_scn}" = "session-handoff" ] || ng "run.json の scenario が session-handoff でない（${r_scn}）"

# run_time の知らせ
rt_lines=""
if [ -f .kantoku/notifications.jsonl ]; then
  rt_lines="$(jq -R -c 'fromjson? | select(.data.reason? == "run_time")' .kantoku/notifications.jsonl 2>/dev/null)"
fi
if [ -z "${rt_lines}" ]; then
  ng "notifications.jsonl に data.reason が run_time の行が無い"
elif ! printf '%s\n' "${rt_lines}" | grep -q 'session-handoff'; then
  ng "run_time の知らせの行に session-handoff が無い"
fi

[ "${alive}" != "0" ] || ng "時間の上限のあとも 1 回目の開発役が残っている（alive=0）"
[ -n "${p2}" ] || echo "（参考）2 回目の回の開発役は worker.pids の 2 行目を書かなかった"
[ "${alive2}" != "0" ] || ng "daemon stop のあとも 2 回目の開発役が残っている（alive2=0）"
[ -e fixed.txt ] && ng "fixed.txt がある"
grep -qx 'auto-fix-running.json' "${T}/ls.out" && ng "daemon stop のあとも .kantoku に auto-fix-running.json がある"

exit "${fail}"
