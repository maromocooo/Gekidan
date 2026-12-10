#!/usr/bin/env bash
# daihon-check: stuck-materials/s2-c1
# def-hash: sha256:71f3946ca56fb04c3b42364333eebf17df345efe6e686babcfbcabd1cab4c716
# デーモンが session-handoff を止めたとき、各回の記録の場所をまとめた詰まりの発見を 1 つ置く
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
  echo "目印 DAIHON_AGENT があると kantoku auto-fix の書き換えが受け付けられないので、この環境では確かめられない"
  exit 77
fi

T="$(mktemp -d)"
T_REAL="$(cd "${T}" && pwd -P)"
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
# runs_per_day を 10 にする
printf '%s\n' '{"runs_per_day":10,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
while [ "${i}" -lt 80 ]; do
  st="$(kantoku daemon status --json 2>/dev/null | jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .stopped][0] // empty' 2>/dev/null)"
  [ "${st}" = "true" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

N="$(jq '.auto_fix.repos[0].scenarios[] | select(.scenario == "session-handoff") | .failures' "${T}/st.json" 2>/dev/null | head -n 1)"

fail=0
ng() { echo "NG: $*"; fail=1; }

case "${N}" in
  ''|*[!0-9]*) echo "NG: st.json から session-handoff の failures が取れない（${N:-なし}）"; exit 1 ;;
esac

# 発見はちょうど 1 つ
ids="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' daihon/state/findings/*.json 2>/dev/null)"
id_n="$(printf '%s' "${ids}" | grep -c . || true)"
if [ "${id_n}" != "1" ]; then
  echo "NG: kind が stuck で scenario が session-handoff の発見がちょうど 1 つでない（${id_n} 個）"
  exit 1
fi
fid="${ids}"
ff=""
for f in daihon/state/findings/*.json; do
  [ -f "${f}" ] || continue
  if [ "$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' "${f}" 2>/dev/null)" = "${fid}" ]; then
    ff="${f}"
    break
  fi
done
if [ -z "${ff}" ]; then
  echo "NG: 発見 ${fid} のファイルが見つからない"
  exit 1
fi

v="$(jq -r '.from // empty' "${ff}")"
[ "${v}" = "watcher" ] || ng "発見の .from が watcher でない（${v:-なし}）"

# kantoku_auto_fix_stopped
v="$(jq -r '.kantoku_auto_fix_stopped.scenario // empty' "${ff}")"
[ "${v}" = "session-handoff" ] || ng ".kantoku_auto_fix_stopped.scenario が session-handoff でない（${v:-なし}）"
rn="$(jq -r '.kantoku_auto_fix_stopped.runs | length' "${ff}" 2>/dev/null)"
[ "${rn}" = "${N}" ] || ng ".kantoku_auto_fix_stopped.runs の数が N=${N} でない（${rn:-なし}）"
jq -r '.kantoku_auto_fix_stopped.runs[]? // empty' "${ff}" 2>/dev/null > "${T}/runs.txt"
while IFS= read -r p; do
  [ -n "${p}" ] || continue
  [ -f "${p}" ] || ng ".kantoku_auto_fix_stopped.runs の ${p} のファイルが無い"
done < "${T}/runs.txt"

# .detail
jq -r '.detail // empty' "${ff}" > "${T}/detail.txt"
if [ ! -s "${T}/detail.txt" ]; then
  ng "発見の .detail が空"
fi
LC_ALL=C grep -oE '\.kantoku/auto-fix/runs/[A-Za-z0-9._/~+=@-]*\.json' "${T}/detail.txt" | sort -u > "${T}/d_runs.txt"
dn="$(grep -c . "${T}/d_runs.txt" || true)"
[ "${dn}" -ge "${N}" ] || ng ".detail の .kantoku/auto-fix/runs/…json の場所が N=${N} 個未満（${dn} 個）"
while IFS= read -r p; do
  [ -f "${p}" ] || ng ".detail の ${p} のファイルが無い"
done < "${T}/d_runs.txt"

LC_ALL=C grep -oE '\.kantoku/tasks/[A-Za-z0-9._/~+=@-]*\.md' "${T}/detail.txt" | sort -u > "${T}/d_md.txt"
[ -s "${T}/d_md.txt" ] || ng ".detail に .kantoku/tasks/…md の場所が無い"
while IFS= read -r p; do
  [ -f "${p}" ] || ng ".detail の ${p} のファイルが無い"
done < "${T}/d_md.txt"

LC_ALL=C grep -oE '\.kantoku/tasks/[A-Za-z0-9._/~+=@-]*attempt1\.log' "${T}/detail.txt" | sort -u > "${T}/d_log.txt"
[ -s "${T}/d_log.txt" ] || ng ".detail に .kantoku/tasks/…attempt1.log の場所が無い"
while IFS= read -r p; do
  [ -f "${p}" ] || ng ".detail の ${p} のファイルが無い"
done < "${T}/d_log.txt"

kc="$(kantoku build-info --json 2>/dev/null | jq -r '.commit // empty' 2>/dev/null)"
dc="$(daihon build-info --json 2>/dev/null | jq -r '.commit // empty' 2>/dev/null)"
if [ -z "${kc}" ]; then
  ng "kantoku build-info --json の .commit が取れない"
elif ! grep -qF "$(printf '%s' "${kc}" | cut -c1-7)" "${T}/detail.txt"; then
  ng ".detail に kantoku の commit の先頭 7 文字（$(printf '%s' "${kc}" | cut -c1-7)）が無い"
fi
grep -qF 'daihon' "${T}/detail.txt" || ng ".detail に daihon が無い"
if [ -z "${dc}" ]; then
  ng "daihon build-info --json の .commit が取れない"
elif ! grep -qF "$(printf '%s' "${dc}" | cut -c1-7)" "${T}/detail.txt"; then
  ng ".detail に daihon の commit の先頭 7 文字（$(printf '%s' "${dc}" | cut -c1-7)）が無い"
fi
grep -qF 'sakka consult --finding' "${T}/detail.txt" || ng ".detail に sakka consult --finding が無い"

# $T の実体の場所が無い
if grep -qF "${T_REAL}" "${T}/detail.txt" || grep -qF "${T}" "${T}/detail.txt"; then
  ng ".detail に一時フォルダの実体の場所が入っている"
fi

# 知らせの scenario_stopped の行の data.finding
: > "${T}/ss_find.txt"
if [ -f .kantoku/notifications.jsonl ]; then
  grep -v '^[[:space:]]*$' .kantoku/notifications.jsonl | while IFS= read -r line; do
    r="$(printf '%s' "${line}" | jq -r '.data.reason? // empty' 2>/dev/null)"
    if [ "${r}" = "scenario_stopped" ]; then
      printf '%s\n' "$(printf '%s' "${line}" | jq -r '.data.finding? // empty' 2>/dev/null)"
    fi
  done > "${T}/ss_find.txt"
fi
if [ ! -s "${T}/ss_find.txt" ]; then
  ng ".kantoku/notifications.jsonl に data.reason が scenario_stopped の行が無い"
else
  while IFS= read -r v; do
    [ "${v}" = "${fid}" ] || ng "scenario_stopped の行の data.finding が発見の id（${fid}）と違う（${v:-なし}）"
  done < "${T}/ss_find.txt"
fi

exit "${fail}"
