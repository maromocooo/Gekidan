#!/usr/bin/env bash
# daihon-check: stuck-same-reason/s2-c1
# def-hash: sha256:c7f976b1357b22cf693a223056d9b4f560b33c641550b15be604ee14d0eefc1f
# same_reason_stop を false にすると、同じ理由でも 3 回まで数え、知らせの本文だけ「同じ理由で 2 回め」「同じ理由で 3 回め」と言い分ける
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

# s1-c1 と同じ準備（daemon-auto-fix s1-c1 の準備 A、runs_per_day を 10）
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
# runs_per_day を 10 にし、same_reason_stop を false にする
printf '%s\n' '{"runs_per_day":10,"run_time":"40s","poll":"1s","same_reason_stop":false}' > "${T}/s/auto-fix.json"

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
while [ "${i}" -lt 80 ]; do
  st="$(kantoku daemon status --json 2>/dev/null | jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .stopped][0] // empty' 2>/dev/null)"
  [ "${st}" = "true" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1
cp .kantoku/notifications.jsonl "${T}/notes.jsonl" 2>/dev/null || : > "${T}/notes.jsonl"

fail=0
ng() { echo "NG: $*"; fail=1; }

# st.json
sel='[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0]'
f="$(jq -r "${sel} | .failures // empty" "${T}/st.json" 2>/dev/null)"
[ "${f}" = "3" ] || ng "st.json で session-handoff の failures が 3 でない（${f:-なし}）"
s="$(jq -r "${sel} | .stopped // empty" "${T}/st.json" 2>/dev/null)"
[ "${s}" = "true" ] || ng "st.json で session-handoff の stopped が true でない（${s:-なし}）"

pick() {
  grep -v '^[[:space:]]*$' "${T}/notes.jsonl" | while IFS= read -r line; do
    r="$(printf '%s' "${line}" | jq -r '.data.reason? // empty' 2>/dev/null)"
    [ "${r}" = "$1" ] && printf '%s\n' "${line}"
  done
}

# merge_blocked の行
pick merge_blocked > "${T}/mb.jsonl"
mb_n="$(grep -c . "${T}/mb.jsonl" || true)"
[ "${mb_n}" = "3" ] || ng "data.reason が merge_blocked の行が 3 つでない（${mb_n} 行）"
l1="$(sed -n 1p "${T}/mb.jsonl")"
l2="$(sed -n 2p "${T}/mb.jsonl")"
l3="$(sed -n 3p "${T}/mb.jsonl")"
if [ -n "${l1}" ]; then
  case "${l1}" in
    *同じ理由*) ng "1 つめの merge_blocked の行に「同じ理由」がある" ;;
  esac
else
  ng "1 つめの merge_blocked の行が無い"
fi
if [ -n "${l2}" ]; then
  case "${l2}" in
    *同じ理由で\ 2\ 回め*) : ;;
    *) ng "2 つめの merge_blocked の行に「同じ理由で 2 回め」が無い" ;;
  esac
else
  ng "2 つめの merge_blocked の行が無い"
fi
if [ -n "${l3}" ]; then
  case "${l3}" in
    *同じ理由で\ 3\ 回め*) : ;;
    *) ng "3 つめの merge_blocked の行に「同じ理由で 3 回め」が無い" ;;
  esac
else
  ng "3 つめの merge_blocked の行が無い"
fi

# scenario_stopped の行はちょうど 1 つ
pick scenario_stopped > "${T}/ss.jsonl"
ss_n="$(grep -c . "${T}/ss.jsonl" || true)"
[ "${ss_n}" = "1" ] || ng "data.reason が scenario_stopped の行がちょうど 1 つでない（${ss_n} 行）"

exit "${fail}"
