#!/usr/bin/env bash
# daihon-check: daemon-auto-merge/s1-c2
# def-hash: sha256:f4188d2fc35d005f62b8f6940a36678492bce2c0945e2d5aeaae510591e71016
# 判定が merge しないで直しが残ったら、シナリオごとのブランチ（2 回目は -2）に残して dev の先頭に戻る。人の記録は commit に入らず残る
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

# 準備 B（準備 A の git init を -b dev にし、commit の前に user を設定する）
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
# runs_per_day を 2 にし、"same_reason_stop":false を足す
printf '%s\n' '{"runs_per_day":2,"run_time":"40s","poll":"1s","same_reason_stop":false}' > "${T}/s/auto-fix.json"

# commit のあとで、台本の外から人の記録が置かれたことに見立てる（commit しない）
HF="f-20261206-human-keep-1.json"
printf '%s\n' '{"daihon":2,"id":"f-20261206-human-keep-1","at":"2026-12-06T09:00:00+09:00","from":"human","kind":"other","summary":"人が置いた記録"}' > "${T}/w/daihon/state/findings/${HF}"

kantoku auto-fix --enable --worker "cmd:sh ${T}/fix.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

# daily_limit になるまで最大 60 秒待つ。直しが残ったまま fix_left で待ち続けるなら daily_limit には来ないので、続けて 3 回見たら待つのをやめる
i=0
left=0
while [ "${i}" -lt 60 ]; do
  r="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${r}" = "daily_limit" ] && break
  if [ "${r}" = "fix_left" ]; then
    left=$((left + 1))
    [ "${left}" -ge 3 ] && break
  else
    left=0
  fi
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

cur="$(git branch --show-current 2>/dev/null)"
[ "${cur}" = "dev" ] || ng "git branch --show-current が dev でない（${cur}）"

nl="$(git log --oneline dev 2>/dev/null | wc -l | tr -d ' ')"
[ "${nl}" = "1" ] || ng "git log --oneline dev が 1 行でない（${nl} 行）"

[ ! -e fixed.txt ] || ng "作業中のフォルダに fixed.txt がある"

other="$(git status --porcelain | grep -v '^.. \.kantoku/' | grep -vF "${HF}" || true)"
[ -z "${other}" ] || ng "git status に .kantoku/ と ${HF} 以外の行がある: $(printf '%s' "${other}" | tr '\n' ' ')"

for b in auto-fix/session-handoff auto-fix/session-handoff-2; do
  if ! git rev-parse --verify -q "${b}" >/dev/null 2>&1; then
    ng "ブランチ ${b} が無い"
    continue
  fi
  files="$(git ls-tree -r --name-only "${b}" 2>/dev/null)"
  printf '%s\n' "${files}" | grep -qx 'fixed.txt' || ng "ブランチ ${b} に fixed.txt が無い"
  if printf '%s\n' "${files}" | grep -qF "${HF}"; then
    ng "ブランチ ${b} に ${HF} が入っている"
  fi
done

f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .failures][0] // empty' "${T}/st.json" 2>/dev/null)"
[ "${f}" = "2" ] || ng "st.json で session-handoff の failures が 2 でない（${f:-なし}）"
l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
[ "${l_out}" = "kept" ] || ng "last.outcome が kept でない（${l_out:-なし}）"
l_br="$(jq -r '.auto_fix.repos[0].last.branch // empty' "${T}/st.json" 2>/dev/null)"
[ "${l_br}" = "auto-fix/session-handoff-2" ] || ng "last.branch が auto-fix/session-handoff-2 でない（${l_br:-なし}）"

nf=".kantoku/notifications.jsonl"
brs=""
if [ -f "${nf}" ]; then
  brs="$(jq -R -r 'fromjson? | select(.data.reason? == "merge_blocked") | (.data.branch // "")' "${nf}" 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')"
fi
[ "${brs}" = "auto-fix/session-handoff auto-fix/session-handoff-2" ] || ng "merge_blocked の知らせの data.branch の並びが auto-fix/session-handoff auto-fix/session-handoff-2 でない（${brs:-なし}）"

exit "${fail}"
