#!/usr/bin/env bash
# daihon-check: stuck-materials/s2-c2
# def-hash: sha256:6465b7050f1a456a8af8eee4e01b917937ce8ae75e1b35d4f209951f9a58a330
# session-handoff が止まったあと --release で外して、また止まったら、新しい詰まりの発見を置く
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

# s2-c1 と同じ準備（daemon-auto-fix の s1-c1 の準備 A、runs_per_day を 10）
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
printf '%s\n' '{"runs_per_day":10,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi

sh_stopped() {
  kantoku daemon status --json 2>/dev/null | jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .stopped][0] // empty' 2>/dev/null
}
wait_stopped() {
  i=0
  while [ "${i}" -lt 80 ]; do
    [ "$(sh_stopped)" = "true" ] && return 0
    sleep 1
    i=$((i + 1))
  done
  return 1
}

# 1 回め
if ! kantoku daemon start >"${T}/start1.out" 2>&1; then
  echo "NG: kantoku daemon start（1 回め）が失敗した: $(tail -n 3 "${T}/start1.out" | tr '\n' ' ')"
  exit 1
fi
if ! wait_stopped; then
  echo "NG: 80 秒待っても session-handoff の stopped が true にならない（1 回め）"
  exit 1
fi

# 外して、もう一度
kantoku daemon stop >"${T}/stop1.out" 2>&1
if ! kantoku auto-fix --release session-handoff >"${T}/release.out" 2>&1; then
  echo "NG: kantoku auto-fix --release session-handoff が失敗した: $(tail -n 3 "${T}/release.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku daemon start >"${T}/start2.out" 2>&1; then
  echo "NG: kantoku daemon start（2 回め）が失敗した: $(tail -n 3 "${T}/start2.out" | tr '\n' ' ')"
  exit 1
fi
if ! wait_stopped; then
  echo "NG: 80 秒待っても session-handoff の stopped がまた true にならない（2 回め）"
  exit 1
fi
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

# kind が stuck で scenario が session-handoff の発見（id と created/ファイル）
: > "${T}/finds.txt"
for f in daihon/state/findings/*.json; do
  [ -f "${f}" ] || continue
  jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' "${f}" 2>/dev/null | while IFS= read -r id; do
    [ -n "${id}" ] && printf '%s\t%s\n' "${id}" "${f}"
  done >> "${T}/finds.txt"
done
fn="$(grep -c . "${T}/finds.txt" || true)"
if [ "${fn}" != "2" ]; then
  echo "NG: kind が stuck で scenario が session-handoff の発見がちょうど 2 つでない（${fn} 個）"
  exit 1
fi
id1="$(sed -n 1p "${T}/finds.txt" | cut -f1)"
f1="$(sed -n 1p "${T}/finds.txt" | cut -f2)"
id2="$(sed -n 2p "${T}/finds.txt" | cut -f1)"
f2="$(sed -n 2p "${T}/finds.txt" | cut -f2)"
[ "${id1}" != "${id2}" ] || ng "2 つの発見の id が同じ（${id1}）"

# 前とあとを見分ける: 前の発見の runs は、1 回めに止まったときの回の記録
jq -r '.kantoku_auto_fix_stopped.runs[]? // empty' "${f1}" 2>/dev/null | sort > "${T}/r1.txt"
jq -r '.kantoku_auto_fix_stopped.runs[]? // empty' "${f2}" 2>/dev/null | sort > "${T}/r2.txt"
[ -s "${T}/r1.txt" ] || ng "発見 ${id1} の .kantoku_auto_fix_stopped.runs が無いか空"
[ -s "${T}/r2.txt" ] || ng "発見 ${id2} の .kantoku_auto_fix_stopped.runs が無いか空"
# どちらが前でも、2 つの runs に同じ場所が 1 つも無いことを確かめる（前後どちらから見ても同じ条件）
common="$(comm -12 "${T}/r1.txt" "${T}/r2.txt" | grep -c . || true)"
if [ "${common}" != "0" ]; then
  ng "あとの発見の .kantoku_auto_fix_stopped.runs に、前の発見の runs にある場所が ${common} 個ある: $(comm -12 "${T}/r1.txt" "${T}/r2.txt" | head -n 3 | tr '\n' ' ')"
fi

# 知らせの scenario_stopped の行
: > "${T}/ss_find.txt"
if [ -f .kantoku/notifications.jsonl ]; then
  jq -rR 'fromjson? | select(.data.reason? == "scenario_stopped") | (.data.finding // "" | tostring)' .kantoku/notifications.jsonl > "${T}/ss_find.txt" 2>/dev/null
fi
sn="$(grep -c '' "${T}/ss_find.txt" || true)"
if [ "${sn}" != "2" ]; then
  ng ".kantoku/notifications.jsonl に data.reason が scenario_stopped の行が 2 つでない（${sn} 個）"
fi
grep -qxF "${id1}" "${T}/ss_find.txt" || ng "scenario_stopped の行の data.finding に発見 ${id1} の id が無い（$(tr '\n' ' ' < "${T}/ss_find.txt")）"
grep -qxF "${id2}" "${T}/ss_find.txt" || ng "scenario_stopped の行の data.finding に発見 ${id2} の id が無い（$(tr '\n' ' ' < "${T}/ss_find.txt")）"

exit "${fail}"
