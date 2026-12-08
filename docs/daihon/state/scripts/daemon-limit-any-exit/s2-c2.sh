#!/usr/bin/env bash
# daihon-check: daemon-limit-any-exit/s2-c2
# def-hash: sha256:b87ac56ab4e2105881d3e2d1b346301d75b22909cbb6552280ac479254bb44cc
# 準備 L のあと、有効にせずにデーモンを起こし、状況の表示に既定の上限の文 6 つと source default が出て、
# auto-fix.json に agent_limit_patterns を書くと、効いている文が設定のものに替わり source config になるか確かめる。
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
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

# 準備 E と同じ偽の claude と codex
mkdir -p "${T}/bin"
for name in claude codex; do
  cat > "${T}/bin/${name}" <<EOF
#!/bin/sh
if [ "\${1:-}" = "--version" ]; then
  echo "0.0.0 (fake)"
  exit 0
fi
echo "${name}" >> "${T}/calls"
cat "${T}/${name}.out" 2>/dev/null
if [ -f "${T}/${name}.err" ]; then cat "${T}/${name}.err" >&2; fi
if [ -f "${T}/${name}.exit" ]; then exit "\$(cat "${T}/${name}.exit")"; fi
exit 0
EOF
  chmod +x "${T}/bin/${name}"
done
export PATH="${T}/bin:${PATH}"

# 有効にせずにデーモンを起こす
if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi
sleep 3
kantoku daemon status --json > "${T}/st1.json" 2>"${T}/st1.err"
kantoku daemon status > "${T}/st1.txt" 2>>"${T}/st1.err"

# 上限の文を設定に書く
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s","agent_limit_patterns":["FAKE-QUOTA-7c1"]}' > "${T}/s/auto-fix.json"
i=0
while [ "${i}" -lt 10 ]; do
  s="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.limits.agent_limit_patterns_source // empty' 2>/dev/null)"
  [ "${s}" = "config" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon status --json > "${T}/st2.json" 2>"${T}/st2.err"
kantoku daemon status > "${T}/st2.txt" 2>>"${T}/st2.err"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $1"; fail=1; }

for f in st1 st2; do
  if ! jq -e . "${T}/${f}.json" >/dev/null 2>&1; then
    echo "NG: ${f}.json が JSON として読めない: $(head -c 300 "${T}/${f}.json") / $(tail -n 3 "${T}/${f}.err" | tr '\n' ' ')"
    exit 1
  fi
done

# st1.json: 既定の 6 つと source default
n1="$(jq '.auto_fix.limits.agent_limit_patterns | if type == "array" then length else -1 end' "${T}/st1.json")"
[ "${n1}" = "6" ] || ng "st1.json の .auto_fix.limits.agent_limit_patterns がちょうど 6 つでない（$(jq -c '.auto_fix.limits.agent_limit_patterns' "${T}/st1.json" | head -c 300)）"
for p in "hit your limit" "hit your session limit" "hit your weekly limit" "hit your usage limit" "usage limit reached" "usage_limit_reached"; do
  if ! jq -e --arg p "${p}" '(.auto_fix.limits.agent_limit_patterns // []) | if type == "array" then index([$p]) != null else false end' "${T}/st1.json" >/dev/null 2>&1; then
    ng "st1.json の .auto_fix.limits.agent_limit_patterns に「${p}」が無い"
  fi
done
src1="$(jq -r '.auto_fix.limits.agent_limit_patterns_source // "null"' "${T}/st1.json")"
[ "${src1}" = "default" ] || ng "st1.json の .auto_fix.limits.agent_limit_patterns_source が default でない（${src1}）"

# st1.txt: 使用量の上限の文 の行に 既定 と hit your usage limit
l1="$(grep -F '使用量の上限の文' "${T}/st1.txt")"
if [ -z "${l1}" ]; then
  ng "st1.txt に「使用量の上限の文」を含む行が無い（$(head -c 600 "${T}/st1.txt" | tr '\n' ' ')）"
else
  printf '%s\n' "${l1}" | grep -F '既定' | grep -qF 'hit your usage limit' \
    || ng "st1.txt の「使用量の上限の文」の行に「既定」と「hit your usage limit」がそろっていない（${l1}）"
fi

# st2.json: ["FAKE-QUOTA-7c1"] と source config
p2="$(jq -c '.auto_fix.limits.agent_limit_patterns' "${T}/st2.json")"
[ "${p2}" = '["FAKE-QUOTA-7c1"]' ] || ng "st2.json の .auto_fix.limits.agent_limit_patterns が [\"FAKE-QUOTA-7c1\"] でない（$(printf '%s' "${p2}" | head -c 300)）"
src2="$(jq -r '.auto_fix.limits.agent_limit_patterns_source // "null"' "${T}/st2.json")"
[ "${src2}" = "config" ] || ng "st2.json の .auto_fix.limits.agent_limit_patterns_source が config でない（${src2}）"

# st2.txt: 使用量の上限の文 の行に 設定 と FAKE-QUOTA-7c1、hit your usage limit は無い
l2="$(grep -F '使用量の上限の文' "${T}/st2.txt")"
if [ -z "${l2}" ]; then
  ng "st2.txt に「使用量の上限の文」を含む行が無い（$(head -c 600 "${T}/st2.txt" | tr '\n' ' ')）"
else
  printf '%s\n' "${l2}" | grep -F '設定' | grep -qF 'FAKE-QUOTA-7c1' \
    || ng "st2.txt の「使用量の上限の文」の行に「設定」と「FAKE-QUOTA-7c1」がそろっていない（${l2}）"
  if printf '%s\n' "${l2}" | grep -qF 'hit your usage limit'; then
    ng "st2.txt の「使用量の上限の文」の行に「hit your usage limit」がある（${l2}）"
  fi
fi

if [ "${fail}" != "0" ]; then
  echo "--- st1.json の auto_fix ---"
  jq -c '.auto_fix' "${T}/st1.json" | head -c 1500
  echo
fi
exit "${fail}"
