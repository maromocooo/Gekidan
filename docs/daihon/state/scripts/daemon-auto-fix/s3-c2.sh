#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s3-c2
# def-hash: sha256:c1463453f065820535b6b4c35858976b8261434706784d9db649f97ca88950ad
# 詳細のチェックの定義が変わったら、入れられずに終わった回の数が 0 に戻る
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

# runs_per_day を 1 にする
printf '%s\n' '{"runs_per_day":1,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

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
while [ "${i}" -lt 30 ]; do
  r="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${r}" = "daily_limit" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null

# session-handoff の s2-c1 の行の末尾に（確認）を足して commit する
md="daihon/scenarios/session-handoff.md"
awk '{ if ($0 ~ /^- \[[^]]*\] s2-c1:/) print $0 "（確認）"; else print $0 }' "${md}" > "${T}/sh.md" && cat "${T}/sh.md" > "${md}"
grep -q '^- \[[^]]*\] s2-c1:.*（確認）$' "${md}" || { echo "NG: s2-c1 の行に（確認）を足せない"; exit 1; }
git add "${md}" && git -c user.name=t -c user.email=t@example.invalid commit -qm "s2-c1 を直す" || { echo "NG: 定義を変えた commit ができない"; exit 1; }

sleep 3
kantoku daemon status --json > "${T}/st2.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

sel='[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0]'
f1="$(jq -r "${sel} | .failures // empty" "${T}/st1.json" 2>/dev/null)"
[ "${f1}" = "1" ] || ng "st1.json で session-handoff の failures が 1 でない（${f1:-なし}）"
f2="$(jq -r "${sel} | .failures // empty" "${T}/st2.json" 2>/dev/null)"
[ "${f2}" = "0" ] || ng "st2.json で session-handoff の failures が 0 でない（${f2:-なし}）"
s2="$(jq -r "${sel} | if . == null then empty else (.stopped | tostring) end" "${T}/st2.json" 2>/dev/null)"
[ "${s2}" = "false" ] || ng "st2.json で session-handoff の stopped が false でない（${s2:-なし}）"

exit "${fail}"
