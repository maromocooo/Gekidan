#!/usr/bin/env bash
# daihon-check: stuck-materials/s1-c1
# def-hash: sha256:8a0986948c56844596e1e1a54d07594c4d18a54aa683ce5bae28628ea9b37115
# デーモンが回した 1 本ごとに .kantoku/auto-fix/runs/ に記録を残す（runs_per_day=2 で 2 本）
set -u

ROOT="$(pwd)"
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -x "${ROOT}/.tools/bin/daihon" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku・daihon か Daihon/examples/v2 が無いので確かめられない"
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

# runs_per_day を 2 にする
printf '%s\n' '{"runs_per_day":2,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

if ! kantoku fix --enqueue session-start >"${T}/enq.out" 2>&1; then
  echo "NG: kantoku fix --enqueue session-start が失敗した: $(tail -n 3 "${T}/enq.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

reached=0
i=0
while [ "${i}" -lt 60 ]; do
  r="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  if [ "${r}" = "daily_limit" ]; then reached=1; break; fi
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${reached}" = "1" ] || ng "60 秒待っても .auto_fix.repos[0].reason が daily_limit にならない（${r:-なし}）"

head_now="$(git rev-parse HEAD)"
daihon_commit="$(daihon build-info --json 2>/dev/null | jq -r '.commit // empty' 2>/dev/null)"
[ -n "${daihon_commit}" ] || ng "daihon build-info --json の .commit が取れない"

files=()
if [ -d .kantoku/auto-fix/runs ]; then
  for f in .kantoku/auto-fix/runs/*.json; do
    [ -f "${f}" ] && files+=("${f}")
  done
fi
n="${#files[@]}"
if [ "${n}" != "2" ]; then
  ng ".kantoku/auto-fix/runs/ の .json がちょうど 2 つでない（${n} 個: $(ls .kantoku/auto-fix/runs 2>/dev/null | tr '\n' ' ')）"
else
  has_h=0
  has_s=0
  for f in "${files[@]}"; do
    base="$(basename "${f}")"
    case "${base}" in
      *session-handoff*) has_h=1; scen=session-handoff ;;
      *session-start*) has_s=1; scen=session-start ;;
      *) ng "回の記録 ${base} の名前に session-handoff も session-start も無い"; continue ;;
    esac
    if ! jq -e . "${f}" >/dev/null 2>&1; then
      ng "回の記録 ${base} が jq で読めない"
      continue
    fi
    v="$(jq -r '.scenario // empty' "${f}")"
    [ "${v}" = "${scen}" ] || ng "${base} の .scenario が ${scen} でない（${v:-なし}）"
    v="$(jq -r '.outcome // empty' "${f}")"
    [ "${v}" = "merge_blocked" ] || ng "${base} の .outcome が merge_blocked でない（${v:-なし}）"
    v="$(jq -r '.head // empty' "${f}")"
    [ "${v}" = "${head_now}" ] || ng "${base} の .head が git rev-parse HEAD（${head_now}）と違う（${v:-なし}）"
    v="$(jq -r '.fix.merge // empty | if type == "string" then . else tojson end' "${f}" 2>/dev/null)"
    [ -n "${v}" ] || ng "${base} の .fix.merge が空"
    v="$(jq -r '.kantoku.commit // empty' "${f}")"
    [ -n "${v}" ] || ng "${base} の .kantoku.commit が空"
    v="$(jq -r '.tools.daihon.commit // empty' "${f}")"
    [ -n "${daihon_commit}" ] && [ "${v}" = "${daihon_commit}" ] || ng "${base} の .tools.daihon.commit が daihon build-info の commit（${daihon_commit:-なし}）と違う（${v:-なし}）"
  done
  [ "${has_h}" = "1" ] || ng "回の記録の名前に session-handoff のものが無い"
  [ "${has_s}" = "1" ] || ng "回の記録の名前に session-start のものが無い"
fi

if [ ! -f .kantoku/auto-fix/fix.json ]; then
  ng ".kantoku/auto-fix/fix.json が無い"
elif ! grep -q 'session-start' .kantoku/auto-fix/fix.json; then
  ng ".kantoku/auto-fix/fix.json に session-start が無い"
fi

exit "${fail}"
