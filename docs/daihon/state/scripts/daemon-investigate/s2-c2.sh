#!/usr/bin/env bash
# daihon-check: daemon-investigate/s2-c2
# def-hash: sha256:5221a81490108e1c830215cd5c4a929e44434b63f132aaf1651b71fbc79dc542
# 調べ役が時間の上限（3 秒）までに終わらないとき、調べ役を止め、調べの結果なし（timeout）で知らせを書く
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN があるシェルでは調べ役が呼べないので、このチェックはここでは確かめられない" >&2
  exit 77
fi
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT があると kantoku auto-fix の書き換えが受け付けられないので、この環境では確かめられない" >&2
  exit 77
fi
for c in jq git mktemp; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が無いので確かめられない" >&2
    exit 77
  fi
done

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない" >&2
  exit 77
fi

T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"
# SAMPLE_CLI_FULL は付けない（試験台は "1" のときだけ全部ある状態になる）
export SAMPLE_CLI_FULL=0

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  # 偽の調べ役が残っていれば止める（子の sleep も）
  if [ -f "${T}/inv.pid" ]; then
    p="$(cat "${T}/inv.pid" 2>/dev/null)"
    if [ -n "${p}" ]; then
      pkill -P "${p}" >/dev/null 2>&1 || true
      kill "${p}" >/dev/null 2>&1 || true
    fi
  fi
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

# 準備 A（daemon-auto-fix の s1-c1）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

cat > "${T}/noop.sh" <<NOOP
#!/bin/sh
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
NOOP
# s2-c1 と同じく runs_per_day は 1
printf '%s\n' '{"runs_per_day":1,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"
# 時間の上限は 3 秒
printf '%s\n' '{"timeout":"3s"}' > "${T}/s/investigate.json"

# 偽の調べ役（s1-c1 と同じ。FAKE_INV=slow のときは自分の番号を残して 60 秒眠る）
cat > "${T}/inv.sh" <<EOF
T="${T}"
EOF
cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
n=$(wc -l < "${T}/inv.calls" | tr -d ' ')
cat > "${T}/inv.prompt.${n}"
emit() {
  if [ "${1}" = noreq ]; then
    printf '{"cause":"product","kind":"test-bed-default","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
  else
    printf '{"cause":"product","kind":"test-bed-default","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
  fi
}
case "${FAKE_INV:-ok}" in
  ok) echo "調べた"; emit ok ;;
  noreq) echo "調べた"; emit noreq ;;
  write) : > inv-wrote.txt; echo "調べた"; emit ok ;;
  slow) echo $$ > "${T}/inv.pid"; sleep 60 ;;
esac
EOF

if ! FAKE_INV=slow kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! FAKE_INV=slow KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

# merge_blocked の行ができるまで（最大 60 秒）待つ
line=""
i=0
while [ "${i}" -lt 60 ]; do
  if [ -f .kantoku/notifications.jsonl ]; then
    line="$(jq -R -c 'fromjson? | select(.data.reason == "merge_blocked")' .kantoku/notifications.jsonl 2>/dev/null | head -n 1)"
    [ -n "${line}" ] && break
  fi
  sleep 1
  i=$((i + 1))
done
sleep 1
kill -0 "$(cat "${T}/inv.pid" 2>/dev/null)" 2>/dev/null
alive=$?
echo "alive=${alive}"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

if [ -z "${line}" ]; then
  ng "60 秒待っても notifications.jsonl に data.reason が merge_blocked の行ができない"
else
  body="$(printf '%s' "${line}" | jq -r '.body // empty')"
  st="$(printf '%s' "${line}" | jq -r '.data.investigation.status // empty')"
  [ "${st}" = "timeout" ] || ng "merge_blocked の行の data.investigation.status が timeout でない（${st:-なし}）"
  printf '%s' "${body}" | grep -qF -- '調べ役: 結果なし' || ng "merge_blocked の行の本文に「調べ役: 結果なし」が無い"
fi
[ "${alive}" != "0" ] || ng "時間の上限を過ぎても調べ役（inv.pid のプロセス）が生きている（alive=0）"

exit "${fail}"
