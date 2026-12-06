#!/usr/bin/env bash
# daihon-check: daemon-fix-rebuild/s3-c1
# def-hash: sha256:e94692c4a7ee2181316c5078d9bbfaf7fc436750669a49848fc6f3e998eaf3ac
# デーモンの実行ファイルが新しくなったら、デーモンは新しい実行ファイルで起き直し、有効なリポジトリはそのまま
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

PID1=""
cleanup() {
  if [ -x "${T}/bin/kantoku" ]; then
    "${T}/bin/kantoku" daemon stop >/dev/null 2>&1 || true
  fi
  kantoku daemon stop >/dev/null 2>&1 || true
  if [ -n "${PID1}" ] && kill -0 "${PID1}" 2>/dev/null; then
    kill "${PID1}" 2>/dev/null || true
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

# 何も回らないように上限の設定を消し、実行ファイルの実体を写す
rm "${T}/s/auto-fix.json"
mkdir -p "${T}/bin" && cp -L "${ROOT}/.tools/bin/kantoku" "${T}/bin/kantoku"

if ! "${T}/bin/kantoku" daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi
if ! "${T}/bin/kantoku" auto-fix --enable --worker "cmd:sh ${T}/noop.sh" >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
"${T}/bin/kantoku" daemon status --json > "${T}/st1.json" 2>"${T}/st1.err"
PID1="$(jq -r '.pid // empty' "${T}/st1.json" 2>/dev/null)"
if [ -z "${PID1}" ]; then
  echo "NG: st1.json に pid が無い: $(head -c 300 "${T}/st1.json" | tr '\n' ' ')"
  exit 1
fi

sleep 2
touch "${T}/bin/kantoku"

i=0
while [ "${i}" -lt 20 ]; do
  sleep 1
  p="$("${T}/bin/kantoku" daemon status --json 2>/dev/null | jq -r '.pid // empty' 2>/dev/null)"
  if [ -n "${p}" ] && [ "${p}" != "${PID1}" ]; then
    break
  fi
  i=$((i + 1))
done
"${T}/bin/kantoku" daemon status --json > "${T}/st2.json" 2>"${T}/st2.err"
"${T}/bin/kantoku" daemon stop >/dev/null 2>&1

fail=0
PID2="$(jq -r '.pid // empty' "${T}/st2.json" 2>/dev/null)"
if [ -z "${PID2}" ] || [ "${PID2}" = "${PID1}" ]; then
  echo "NG: st2.json の pid（${PID2}）が st1.json の pid（${PID1}）と違わない（20 秒待っても起き直さない）"
  fail=1
fi
nrepos="$(jq '.auto_fix.repos | length' "${T}/st2.json" 2>/dev/null)"
want="$(cd "${T}/w" && pwd -P)"
root="$(jq -r '.auto_fix.repos[0].root // empty' "${T}/st2.json" 2>/dev/null)"
if [ "${nrepos}" != "1" ]; then
  echo "NG: st2.json の .auto_fix.repos が 1 つでない（${nrepos}）"
  fail=1
elif [ "${root}" != "${want}" ]; then
  echo "NG: st2.json の .auto_fix.repos[0].root（${root}）が作業フォルダ（${want}）と違う"
  fail=1
fi
if kill -0 "${PID1}" 2>/dev/null; then
  echo "NG: 止めたあとも古いデーモン（pid ${PID1}）が生きている"
  fail=1
fi
exit "${fail}"
