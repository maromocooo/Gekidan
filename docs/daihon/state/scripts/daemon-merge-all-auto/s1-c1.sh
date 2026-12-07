#!/usr/bin/env bash
# daihon-check: daemon-merge-all-auto/s1-c1
# def-hash: sha256:384a4796c2008b886a8569144ebd27abd3c09c5028ffb81ede255a95cc251964
# 担当のシナリオの自動のチェック（session-handoff/s1-c1）が通っていなければ、判定によらず dev に入れず、ブランチに残して知らせる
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

# 準備 B（準備 A の git init を -b dev にし、commit の前に user を設定する）。準備 H はしない
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }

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
# runs_per_day を 1 にする
printf '%s\n' '{"runs_per_day":1,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

kantoku auto-fix --enable --worker "cmd:sh ${T}/fix.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

# daily_limit になるまで最大 60 秒待つ
i=0
while [ "${i}" -lt 60 ]; do
  r="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${r}" = "daily_limit" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

l_sc="$(jq -r '.auto_fix.repos[0].last.scenario // empty' "${T}/st.json" 2>/dev/null)"
[ "${l_sc}" = "session-handoff" ] || ng "last.scenario が session-handoff でない（${l_sc:-なし}）"
l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
[ "${l_out}" = "kept" ] || ng "last.outcome が kept でない（${l_out:-なし}）"
l_br="$(jq -r '.auto_fix.repos[0].last.branch // empty' "${T}/st.json" 2>/dev/null)"
[ "${l_br}" = "auto-fix/session-handoff" ] || ng "last.branch が auto-fix/session-handoff でない（${l_br:-なし}）"
if ! jq -e '(.auto_fix.repos[0].last.unpassed // []) | type == "array" and (index("session-handoff/s1-c1") != null)' "${T}/st.json" >/dev/null 2>&1; then
  up="$(jq -c '.auto_fix.repos[0].last.unpassed' "${T}/st.json" 2>/dev/null)"
  ng "last.unpassed に session-handoff/s1-c1 が無い（${up:-なし}）"
fi

f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .failures][0] // empty' "${T}/st.json" 2>/dev/null)"
[ "${f}" = "1" ] || ng "st.json で session-handoff の failures が 1 でない（${f:-なし}）"

cur="$(git branch --show-current 2>/dev/null)"
[ "${cur}" = "dev" ] || ng "git branch --show-current が dev でない（${cur}）"

nl="$(git log --oneline dev 2>/dev/null | wc -l | tr -d ' ')"
[ "${nl}" = "1" ] || ng "git log --oneline dev が 1 行でない（${nl} 行）"

[ ! -e fixed.txt ] || ng "作業中のフォルダに fixed.txt がある"

if git ls-tree -r --name-only auto-fix/session-handoff 2>/dev/null | grep -qx 'fixed.txt'; then
  :
else
  ng "git ls-tree -r --name-only auto-fix/session-handoff に fixed.txt が無い"
fi

nf=".kantoku/notifications.jsonl"
hit=""
if [ -f "${nf}" ]; then
  hit="$(jq -R -r 'fromjson? | select(.data.reason? == "merge_blocked") | tojson' "${nf}" 2>/dev/null | grep -F 'session-handoff/s1-c1' || true)"
fi
[ -n "${hit}" ] || ng ".kantoku/notifications.jsonl に data.reason が merge_blocked で session-handoff/s1-c1 を含む行が無い"

exit "${fail}"
