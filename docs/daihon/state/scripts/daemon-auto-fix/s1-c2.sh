#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s1-c2
# def-hash: sha256:19733e0ed1fb8104c3c3c053118438f753f4fac70eacf8757fe111a57516f4fd
# 有効にすると、デーモンが順番待ちを 1 本回し、直しが残ったら fix_left で待つ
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
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く（commit の前に）
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
rm -rf "${H}"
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

branch0="$(git -C "${T}/w" branch --show-current)"

# 有効にする
kantoku auto-fix --enable --worker "cmd:sh ${T}/fix.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
echo "exit=${code}"
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi

if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
while [ "${i}" -lt 40 ]; do
  st="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].state // empty' 2>/dev/null)"
  [ "${st}" = "waiting" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>"${T}/st.err"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

# 開発役の呼び出し
if [ -f "${T}/calls" ]; then
  n="$(wc -l < "${T}/calls" | tr -d ' ')"
else
  n=0
fi
[ "${n}" = "1" ] || ng "calls がちょうど 1 行でない（${n} 行）"
marks="$(cat "${T}/marks" 2>/dev/null)"
[ "${marks}" = "kantoku-developer" ] || ng "marks が kantoku-developer でない（${marks}）"

# デーモンの状況
want_root="$(cd "${T}/w" && pwd -P)"
r_root="$(jq -r '.auto_fix.repos[0].root // empty' "${T}/st.json" 2>/dev/null)"
r_state="$(jq -r '.auto_fix.repos[0].state // empty' "${T}/st.json" 2>/dev/null)"
r_reason="$(jq -r '.auto_fix.repos[0].reason // empty' "${T}/st.json" 2>/dev/null)"
r_last="$(jq -r '.auto_fix.repos[0].last.scenario // empty' "${T}/st.json" 2>/dev/null)"
r_runs="$(jq -r '.auto_fix.runs_today // empty' "${T}/st.json" 2>/dev/null)"
[ "${r_root}" = "${want_root}" ] || ng "repos[0].root が作業フォルダと違う（${r_root}）"
[ "${r_state}" = "waiting" ] || ng "repos[0].state が waiting でない（${r_state}）"
[ "${r_reason}" = "fix_left" ] || ng "repos[0].reason が fix_left でない（${r_reason}）"
[ "${r_last}" = "session-handoff" ] || ng "repos[0].last.scenario が session-handoff でない（${r_last}）"
[ "${r_runs}" = "1" ] || ng "runs_today が 1 でない（${r_runs}）"

# 作業フォルダ
git status --porcelain | grep -q 'fixed\.txt' || ng "git status --porcelain に fixed.txt が無い"
nlog="$(git log --oneline | wc -l | tr -d ' ')"
[ "${nlog}" = "1" ] || ng "git log --oneline が 1 行でない（${nlog} 行）"
branch1="$(git branch --show-current)"
[ "${branch1}" = "${branch0}" ] || ng "ブランチが変わった（${branch0} → ${branch1}）"

# 知らせ
lines=""
if [ -f .kantoku/notifications.jsonl ]; then
  lines="$(jq -R -c 'fromjson? | select(.kind == "auto_fix" and .data.reason == "fix_left")' .kantoku/notifications.jsonl 2>/dev/null)"
fi
if [ -z "${lines}" ]; then
  nn=0
else
  nn="$(printf '%s\n' "${lines}" | wc -l | tr -d ' ')"
fi
if [ "${nn}" != "1" ]; then
  ng "notifications.jsonl の kind=auto_fix・reason=fix_left の行がちょうど 1 つでない（${nn} 行）"
else
  for w in "session-handoff" "fixed.txt" "merge してよい"; do
    printf '%s' "${lines}" | grep -qF -- "${w}" || ng "fix_left の知らせに「${w}」が無い"
  done
fi

exit "${fail}"
