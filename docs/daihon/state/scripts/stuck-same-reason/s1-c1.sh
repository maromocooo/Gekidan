#!/usr/bin/env bash
# daihon-check: stuck-same-reason/s1-c1
# def-hash: sha256:db03668af443adefc6bbc1778bcd516b39091646d6891119ae9e6a4dd1db0a44
# 同じ理由で入れられずに終わった回が 2 回めになったら、その場で止まり、知らせに「同じ理由で 2 回め」と出る。--release で控えが消える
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

# runs_per_day を 10 にする
printf '%s\n' '{"runs_per_day":10,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

ncalls() {
  if [ -f "${T}/calls" ]; then
    wc -l < "${T}/calls" | tr -d ' '
  else
    echo 0
  fi
}
nblocked() {
  if [ -f .kantoku/notifications.jsonl ]; then
    jq -R -r 'fromjson? | select(.data.reason? == "merge_blocked") | "x"' .kantoku/notifications.jsonl 2>/dev/null | grep -c . || true
  else
    echo 0
  fi
}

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
while [ "${i}" -lt 60 ]; do
  st="$(kantoku daemon status --json 2>/dev/null | jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .stopped][0] // empty' 2>/dev/null)"
  [ "${st}" = "true" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null
calls_st1="$(ncalls)"
kantoku daemon stop >/dev/null 2>&1
calls_stop="$(ncalls)"
cp .kantoku/notifications.jsonl "${T}/notes1.jsonl" 2>/dev/null || : > "${T}/notes1.jsonl"

kantoku auto-fix --release session-handoff >"${T}/release.out" 2>&1

if ! kantoku daemon start >"${T}/start2.out" 2>&1; then
  echo "NG: 2 回目の kantoku daemon start が失敗した: $(tail -n 3 "${T}/start2.out" | tr '\n' ' ')"
  exit 1
fi
i=0
while [ "${i}" -lt 40 ]; do
  [ "$(nblocked)" -ge 3 ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1
cp .kantoku/notifications.jsonl "${T}/notes2.jsonl" 2>/dev/null || : > "${T}/notes2.jsonl"

fail=0
ng() { echo "NG: $*"; fail=1; }

# st1.json
sel='[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0]'
f="$(jq -r "${sel} | .failures // empty" "${T}/st1.json" 2>/dev/null)"
[ "${f}" = "2" ] || ng "st1.json で session-handoff の failures が 2 でない（${f:-なし}）"
s="$(jq -r "${sel} | .stopped // empty" "${T}/st1.json" 2>/dev/null)"
[ "${s}" = "true" ] || ng "st1.json で session-handoff の stopped が true でない（${s:-なし}）"

# 止まるまでの merge_blocked の行
grep -v '^[[:space:]]*$' "${T}/notes1.jsonl" | while IFS= read -r line; do
  r="$(printf '%s' "${line}" | jq -r '.data.reason? // empty' 2>/dev/null)"
  [ "${r}" = "merge_blocked" ] && printf '%s\n' "${line}"
done > "${T}/mb1.jsonl"
mb_n="$(grep -c . "${T}/mb1.jsonl" || true)"
[ "${mb_n}" = "2" ] || ng "止まるまでの data.reason が merge_blocked の行が 2 つでない（${mb_n} 行）"
l1="$(sed -n 1p "${T}/mb1.jsonl")"
l2="$(sed -n 2p "${T}/mb1.jsonl")"
if [ -n "${l1}" ]; then
  case "${l1}" in
    *同じ理由*) ng "1 つめの merge_blocked の行に「同じ理由」がある" ;;
  esac
  sr1="$(printf '%s' "${l1}" | jq -r '.data.same_reason? // empty' 2>/dev/null)"
  [ "${sr1}" = "true" ] && ng "1 つめの merge_blocked の行の data.same_reason が true"
else
  ng "1 つめの merge_blocked の行が無い"
fi

# RFC 3339（時差つき）を秒に直す。読めなければ空
tsdef='def ts: capture("^(?<d>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2})(\\.[0-9]+)?(?<z>Z|[+-][0-9]{2}:[0-9]{2})$") | ((.d + "Z") | fromdateiso8601) - (if .z == "Z" then 0 else (((.z[1:3] | tonumber) * 3600 + (.z[4:6] | tonumber) * 60) * (if .z[0:1] == "-" then -1 else 1 end)) end);'
if [ -n "${l2}" ]; then
  case "${l2}" in
    *同じ理由で\ 2\ 回め*) : ;;
    *) ng "2 つめの merge_blocked の行に「同じ理由で 2 回め」が無い" ;;
  esac
  sr2="$(printf '%s' "${l2}" | jq -r '.data.same_reason? // empty' 2>/dev/null)"
  [ "${sr2}" = "true" ] || ng "2 つめの merge_blocked の行の data.same_reason が true でない（${sr2:-なし}）"
  prev="$(printf '%s' "${l2}" | jq -r '.data.previous_at? // empty' 2>/dev/null)"
  prev_s="$(jq -n -r --arg v "${prev}" "${tsdef}"' ($v | ts) // empty' 2>/dev/null)"
  if [ -z "${prev_s}" ]; then
    ng "2 つめの merge_blocked の行の data.previous_at が時差つきの RFC 3339 の時刻でない（${prev:-なし}）"
  else
    # 1 つめの回の時刻: 1 つめの知らせを書いた時刻から、1 本の時間の上限（40 秒）までさかのぼった範囲にある
    a1_s="$(printf '%s' "${l1}" | jq -r "${tsdef}"' (.at | ts) // empty' 2>/dev/null)"
    a2_s="$(printf '%s' "${l2}" | jq -r "${tsdef}"' (.at | ts) // empty' 2>/dev/null)"
    if [ -n "${a1_s}" ]; then
      ok="$(jq -n --argjson p "${prev_s}" --argjson a "${a1_s}" 'if ($p >= ($a - 45)) and ($p <= ($a + 2)) then "yes" else "no" end' 2>/dev/null)"
      [ "${ok}" = "\"yes\"" ] || ng "data.previous_at（${prev}）が 1 つめの回の時刻（1 つめの知らせは $(printf '%s' "${l1}" | jq -r '.at')）でない"
    fi
    if [ -n "${a2_s}" ]; then
      ok="$(jq -n --argjson p "${prev_s}" --argjson a "${a2_s}" 'if $p < $a then "yes" else "no" end' 2>/dev/null)"
      [ "${ok}" = "\"yes\"" ] || ng "data.previous_at（${prev}）が 2 つめの知らせより前の時刻でない"
    fi
  fi
else
  ng "2 つめの merge_blocked の行が無い"
fi

# scenario_stopped の行
grep -v '^[[:space:]]*$' "${T}/notes1.jsonl" | while IFS= read -r line; do
  r="$(printf '%s' "${line}" | jq -r '.data.reason? // empty' 2>/dev/null)"
  [ "${r}" = "scenario_stopped" ] && printf '%s\n' "${line}"
done > "${T}/ss1.jsonl"
ss_n="$(grep -c . "${T}/ss1.jsonl" || true)"
[ "${ss_n}" = "1" ] || ng "data.reason が scenario_stopped の行がちょうど 1 つでない（${ss_n} 行）"
ls1="$(sed -n 1p "${T}/ss1.jsonl")"
if [ -n "${ls1}" ]; then
  case "${ls1}" in
    *同じ理由で\ 2\ 回め*) : ;;
    *) ng "scenario_stopped の行に「同じ理由で 2 回め」が無い" ;;
  esac
  case "${ls1}" in
    *session-handoff*) : ;;
    *) ng "scenario_stopped の行に session-handoff が無い" ;;
  esac
  srs="$(printf '%s' "${ls1}" | jq -r '.data.same_reason? // empty' 2>/dev/null)"
  [ "${srs}" = "true" ] || ng "scenario_stopped の行の data.same_reason が true でない（${srs:-なし}）"
fi

# 止まったあと起こし直すまで $T/calls は 2 行
[ "${calls_st1}" = "2" ] || ng "止まったあとの \$T/calls が 2 行でない（st1 の時点で ${calls_st1} 行）"
[ "${calls_stop}" = "2" ] || ng "止まったあとの \$T/calls が 2 行でない（デーモンを止めた時点で ${calls_stop} 行）"

# --release のあとの 3 つめの merge_blocked の行
grep -v '^[[:space:]]*$' "${T}/notes2.jsonl" | while IFS= read -r line; do
  r="$(printf '%s' "${line}" | jq -r '.data.reason? // empty' 2>/dev/null)"
  [ "${r}" = "merge_blocked" ] && printf '%s\n' "${line}"
done > "${T}/mb2.jsonl"
l3="$(sed -n 3p "${T}/mb2.jsonl")"
if [ -z "${l3}" ]; then
  ng "--release のあと 40 秒待っても、data.reason が merge_blocked の行が 3 つにならない（$(grep -c . "${T}/mb2.jsonl" || true) 行）"
else
  case "${l3}" in
    *同じ理由*) ng "--release のあとの 3 つめの merge_blocked の行に「同じ理由」がある" ;;
  esac
fi

exit "${fail}"
