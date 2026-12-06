#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s2-c1
# def-hash: sha256:90030804cd896e8905e8b344c7c10c93780c2c0106e004f87a897aa8baf5e73d
# 上限の設定が無ければ no_limits で待ち、設定を書けば起こし直さずに回り始める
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
LIMITS='{"runs_per_day":5,"run_time":"40s","poll":"1s"}'
printf '%s\n' "${LIMITS}" > "${T}/s/auto-fix.json"

# 上限の設定を消す
rm "${T}/s/auto-fix.json"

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
st=""
while [ "${i}" -lt 15 ]; do
  st="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].state // empty' 2>/dev/null)"
  [ "${st}" = "waiting" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null

fail=0
ng() { echo "NG: $*"; fail=1; }

lim="$(jq -c '.auto_fix.limits' "${T}/st1.json" 2>/dev/null)"
has_af="$(jq -r 'if (.auto_fix | type) == "object" and (.auto_fix | has("limits")) then "yes" else "no" end' "${T}/st1.json" 2>/dev/null)"
if [ "${has_af}" != "yes" ] || [ "${lim}" != "null" ]; then
  ng "st1.json の .auto_fix.limits が null でない（${lim:-なし}）"
fi
r_reason="$(jq -r '.auto_fix.repos[0].reason // empty' "${T}/st1.json" 2>/dev/null)"
[ "${r_reason}" = "no_limits" ] || ng "st1.json の repos[0].reason が no_limits でない（${r_reason}）"
[ -e "${T}/calls" ] && ng "上限の設定が無いのに calls ができた（開発役が呼ばれた）"

nn=0
if [ -f .kantoku/notifications.jsonl ]; then
  nn="$(jq -R -c 'fromjson? | select(.data.reason? == "no_limits")' .kantoku/notifications.jsonl 2>/dev/null | wc -l | tr -d ' ')"
fi
[ "${nn}" -ge 1 ] 2>/dev/null || ng "notifications.jsonl に data.reason が no_limits の行が無い"

# 起こし直さずに設定を書く
printf '%s\n' "${LIMITS}" > "${T}/s/auto-fix.json"

i=0
while [ "${i}" -lt 20 ]; do
  [ -e "${T}/calls" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

[ -e "${T}/calls" ] || ng "設定を書いて 20 秒待っても calls ができない"

exit "${fail}"
