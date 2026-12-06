#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s3-c4
# def-hash: sha256:447c8248b24a0385ca9d59bf162c31f6d45de8704d0be189ac951e75a371d7a5
# 開発役の出力が agent_limit_patterns を含むときは、理由を agent_limit にしてデーモン全体を止める（数えない）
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
# 準備 A の上限に agent_limit_patterns を足す
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s","agent_limit_patterns":["FAKE-QUOTA-7c1"]}' > "${T}/s/auto-fix.json"

# 偽の開発役 quota.sh
cat > "${T}/quota.sh" <<QUOTA
#!/bin/sh
echo call >> "${T}/calls"
echo "FAKE-QUOTA-7c1: try again later"
exit 1
QUOTA

kantoku auto-fix --enable --worker "cmd:sh ${T}/quota.sh" --max-retries 1 >"${T}/enable.out" 2>&1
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
  s="$(kantoku daemon status --json 2>/dev/null | jq -c '.auto_fix.stopped // empty' 2>/dev/null)"
  [ -n "${s}" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

reason="$(jq -r '.auto_fix.stopped.reason // empty' "${T}/st.json" 2>/dev/null)"
[ "${reason}" = "agent_limit" ] || ng "st.json の .auto_fix.stopped.reason が agent_limit でない（${reason:-なし}）"

f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0] | if . == null then "" else (.failures | tostring) end' "${T}/st.json" 2>/dev/null)"
[ "${f}" = "0" ] || ng "st.json で session-handoff の failures が 0 でない（${f:-なし}）"

al="$(jq -R -r 'fromjson? | select(.data.reason? == "agent_limit") | tojson' .kantoku/notifications.jsonl 2>/dev/null)"
[ -n "${al}" ] || ng "notifications.jsonl に data.reason が agent_limit の行が無い"

exit "${fail}"
