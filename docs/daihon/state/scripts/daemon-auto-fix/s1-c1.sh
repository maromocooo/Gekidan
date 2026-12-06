#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s1-c1
# def-hash: sha256:40b7f9dff8314983fe1ae56af465fdd2e350dd5fc6b4383ead0216322815fa03
# 有効にしていないリポジトリでは、順番待ちがあってもデーモンは修正ループを回さない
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

# 有効にせずにデーモンを起こす
if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi
sleep 5
kantoku daemon status --json > "${T}/st.json" 2>"${T}/st.err"
kantoku daemon stop >/dev/null 2>&1

fail=0
repos="$(jq -c '.auto_fix.repos' "${T}/st.json" 2>/dev/null)"
if [ "${repos}" != "[]" ]; then
  echo "NG: .auto_fix.repos が [] でない（${repos}）"
  fail=1
fi
rpd="$(jq '.auto_fix.limits.runs_per_day' "${T}/st.json" 2>/dev/null)"
if [ "${rpd}" != "5" ]; then
  echo "NG: .auto_fix.limits.runs_per_day が 5 でない（${rpd}）"
  fail=1
fi
if [ -e "${T}/calls" ]; then
  echo "NG: 有効にしていないのに開発役が呼ばれた（calls がある）"
  fail=1
fi
other="$(git status --porcelain | grep -v '^.. \.kantoku/' || true)"
if [ -n "${other}" ]; then
  echo "NG: git status に .kantoku/ 以外の変更がある: $(printf '%s' "${other}" | tr '\n' ' ')"
  fail=1
fi
exit "${fail}"
