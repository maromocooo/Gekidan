#!/usr/bin/env bash
# daihon-check: daemon-auto-merge/s3-c1
# def-hash: sha256:08efa176477c7a4bd7463068145701fe289a66cbc9a38ca0ce55119fd6ba1e9a
# 作業中のフォルダのブランチが dev でない（main）リポジトリでは、git を書き換えずに fix_left で待ち、知らせに dev が出る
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

# 準備 B（ただし git init は -b main）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く（commit の前に）
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
rm -rf "${H}"
git init -q -b main && git config user.name t && git config user.email t@example.invalid \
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
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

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

# reason が fix_left になるまで最大 60 秒待つ
r=""
i=0
while [ "${i}" -lt 60 ]; do
  r="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${r}" = "fix_left" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${r}" = "fix_left" ] || ng "60 秒待っても .auto_fix.repos[0].reason が fix_left にならない（${r:-なし}）"

cur="$(git branch --show-current 2>/dev/null)"
[ "${cur}" = "main" ] || ng "git branch --show-current が main でない（${cur}）"

nl="$(git log --oneline 2>/dev/null | wc -l | tr -d ' ')"
[ "${nl}" = "1" ] || ng "git log --oneline が 1 行でない（${nl} 行）"

[ -e fixed.txt ] || ng "作業中のフォルダに fixed.txt が残っていない"

brl="$(git branch --list 'auto-fix/*' 2>/dev/null)"
[ -z "${brl}" ] || ng "git branch --list 'auto-fix/*' の出力が空でない: $(printf '%s' "${brl}" | tr '\n' ' ')"

nf=".kantoku/notifications.jsonl"
hit=""
if [ -f "${nf}" ]; then
  hit="$(jq -R -c 'fromjson? | select(.data.reason? == "fix_left")' "${nf}" 2>/dev/null | grep -F 'dev' || true)"
fi
[ -n "${hit}" ] || ng "notifications.jsonl に data.reason が fix_left で dev を含む行が無い"

exit "${fail}"
