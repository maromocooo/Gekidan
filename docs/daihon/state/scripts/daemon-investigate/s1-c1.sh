#!/usr/bin/env bash
# daihon-check: daemon-investigate/s1-c1
# def-hash: sha256:8c7fdeb37166c0fda98d50ca4e860ec8cc0f4bda102a9f138e392d05e1457750
# デーモンが「merge しない」で終わった 1 回めごとに調べ役を回し、見立てが伏せ字つきで知らせに付き、全文が残る
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN があるシェルでは調べ役が呼べないので、このチェックはここでは確かめられない" >&2
  exit 77
fi
for c in jq git mktemp; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が無いので確かめられない" >&2
    exit 77
  fi
done

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない" >&2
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
# runs_per_day は 2 にする
printf '%s\n' '{"runs_per_day":2,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"
printf '%s\n' '{"timeout":"30s"}' > "${T}/s/investigate.json"

# 偽の調べ役（investigate-command の s1-c1 と同じ。ok の cause は product、kind は test-bed-default）
cat > "${T}/inv.sh" <<EOF
T="${T}"
EOF
cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
n=$(wc -l < "${T}/inv.calls" | tr -d ' ')
cat > "${T}/inv.prompt.${n}"
echo "mark=${DAIHON_AGENT-} inside=${GEKIDAN_INSIDE_RUN-}" >> "${T}/inv.env"
emit() {
  if [ "${1}" = noreq ]; then
    printf '{"cause":"product","kind":"test-bed-default","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
  else
    printf '{"cause":"product","kind":"test-bed-default","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
  fi
}
case "${FAKE_INV:-ok}" in
  ok) echo "調べた"; emit ok ;;
  noreq) echo "調べた"; emit noreq ;;
  write) : > inv-wrote.txt; echo "調べた"; emit ok ;;
  slow) echo $$ > "${T}/inv.pid"; sleep 60 ;;
esac
EOF

if ! kantoku fix --enqueue session-start >"${T}/enqueue.out" 2>&1; then
  echo "NG: kantoku fix --enqueue session-start が失敗した: $(tail -n 3 "${T}/enqueue.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

reason=""
i=0
while [ "${i}" -lt 90 ]; do
  reason="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${reason}" = "daily_limit" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${reason}" = "daily_limit" ] || ng "90 秒待っても .auto_fix.repos[0].reason が daily_limit にならない（${reason}）"

# 調べ役の呼び出し
calls=0
[ -f "${T}/inv.calls" ] && calls="$(wc -l < "${T}/inv.calls" | tr -d ' ')"
[ "${calls}" = "2" ] || ng "inv.calls が ${calls} 行（ちょうど 2 行でない）"

# 知らせ
lines=""
if [ -f .kantoku/notifications.jsonl ]; then
  lines="$(jq -R -c 'fromjson? | select(.data.reason == "merge_blocked")' .kantoku/notifications.jsonl 2>/dev/null)"
fi
if [ -z "${lines}" ]; then
  nn=0
else
  nn="$(printf '%s\n' "${lines}" | wc -l | tr -d ' ')"
fi
if [ "${nn}" != "2" ]; then
  ng "notifications.jsonl の data.reason が merge_blocked の行が 2 行でない（${nn} 行）"
fi
k=0
while IFS= read -r line; do
  [ -n "${line}" ] || continue
  k=$((k + 1))
  st="$(printf '%s' "${line}" | jq -r '.data.investigation.status // empty')"
  ca="$(printf '%s' "${line}" | jq -r '.data.investigation.cause // empty')"
  ki="$(printf '%s' "${line}" | jq -r '.data.investigation.kind // empty')"
  fi_="$(printf '%s' "${line}" | jq -r '.data.investigation.file // empty')"
  body="$(printf '%s' "${line}" | jq -r '.body // empty')"
  [ "${st}" = "ok" ] || ng "merge_blocked の ${k} 行めの data.investigation.status が ok でない（${st}）"
  [ "${ca}" = "product" ] || ng "merge_blocked の ${k} 行めの data.investigation.cause が product でない（${ca}）"
  [ "${ki}" = "test-bed-default" ] || ng "merge_blocked の ${k} 行めの data.investigation.kind が test-bed-default でない（${ki}）"
  if [ -z "${fi_}" ]; then
    ng "merge_blocked の ${k} 行めに data.investigation.file が無い"
  else
    case "${fi_}" in
      /*) fp="${fi_}" ;;
      "~/"*) fp="${HOME}/${fi_#\~/}" ;;
      *) fp="${T}/w/${fi_}" ;;
    esac
    [ -f "${fp}" ] || ng "merge_blocked の ${k} 行めの data.investigation.file の場所（${fi_}）にファイルが無い"
  fi
  for s in '調べ役:' '製品の側' 'INV-DIAG-3e1' 'REQ-7a2' '~/inv-x-9'; do
    printf '%s' "${body}" | grep -qF -- "${s}" || ng "merge_blocked の ${k} 行めの本文に「${s}」が無い"
  done
  if printf '%s' "${body}" | grep -qF -- "${HOME}/inv-x-9"; then
    ng "merge_blocked の ${k} 行めの本文に、ホームの値をつないだ inv-x-9 の場所がある"
  fi
done <<LINES
${lines}
LINES

# 2 つめの頼みの文
p="${T}/inv.prompt.2"
if [ ! -f "${p}" ]; then
  ng "inv.prompt.2 が無い（2 つめの頼みの文が無い）"
else
  grep -qE '\.kantoku/auto-fix/runs/[^[:space:]]*session-handoff' "${p}" || ng "inv.prompt.2 に .kantoku/auto-fix/runs/ で始まり session-handoff を含む場所が無い"
fi

# 全文の数
ninv=0
if [ -d .kantoku/investigations ]; then
  ninv="$(find .kantoku/investigations -type f | wc -l | tr -d ' ')"
fi
[ "${ninv}" = "2" ] || ng ".kantoku/investigations/ のファイルが ${ninv} 個（ちょうど 2 つでない）"

exit "${fail}"
