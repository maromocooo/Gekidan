#!/usr/bin/env bash
# daihon-check: daemon-investigate/s2-c1
# def-hash: sha256:fd368ecdafbde673e4849e9a100e36ccc3e45a368391f04c423dc704c4273d66
# 調べ役の答えが型に合わない（request が無い）とき、調べの結果なしで知らせを書き、デーモンも回の数も変えない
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
# runs_per_day は 1 にする
printf '%s\n' '{"runs_per_day":1,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"
printf '%s\n' '{"timeout":"30s"}' > "${T}/s/investigate.json"

# 偽の調べ役（s1-c1 と同じ。FAKE_INV=noreq のときは request の無い JSON を返す）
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

# kantoku fix --enqueue session-start はしない
if ! FAKE_INV=noreq kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! FAKE_INV=noreq KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

reason=""
i=0
while [ "${i}" -lt 60 ]; do
  reason="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${reason}" = "daily_limit" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${reason}" = "daily_limit" ] || ng "60 秒待っても .auto_fix.repos[0].reason が daily_limit にならない（${reason:-なし}）"

# 知らせ
lines=""
if [ -f .kantoku/notifications.jsonl ]; then
  lines="$(jq -R -c 'fromjson? | select(.data.reason == "merge_blocked")' .kantoku/notifications.jsonl 2>/dev/null)"
fi
if [ -z "${lines}" ]; then
  nn=0
else
  nn="$(printf '%s\n' "${lines}" | wc -l | tr -d ' ')"
fi
if [ "${nn}" != "1" ]; then
  ng "notifications.jsonl の data.reason が merge_blocked の行がちょうど 1 つでない（${nn} 行）"
fi
if [ "${nn}" -ge 1 ]; then
  line="$(printf '%s\n' "${lines}" | head -n 1)"
  body="$(printf '%s' "${line}" | jq -r '.body // empty')"
  st="$(printf '%s' "${line}" | jq -r '.data.investigation.status // empty')"
  printf '%s' "${body}" | grep -qF -- '調べ役: 結果なし' || ng "merge_blocked の行の本文に「調べ役: 結果なし」が無い"
  [ "${st}" = "malformed" ] || ng "merge_blocked の行の data.investigation.status が malformed でない（${st:-なし}）"
fi

# デーモンの状態
if [ ! -s "${T}/st.json" ] || ! jq -e . "${T}/st.json" >/dev/null 2>&1; then
  ng "kantoku daemon status --json の出力が JSON として読めない"
else
  stp="$(jq -c '.auto_fix.stopped' "${T}/st.json")"
  [ "${stp}" = "null" ] || ng "st.json の .auto_fix.stopped が null でない（${stp}）"
  fl="$(jq -r '[.auto_fix.repos[]?.scenarios[]? | select(.scenario == "session-handoff") | .failures][0] // empty' "${T}/st.json")"
  [ "${fl}" = "1" ] || ng "st.json の session-handoff の failures が 1 でない（${fl:-なし}）"
fi

exit "${fail}"
