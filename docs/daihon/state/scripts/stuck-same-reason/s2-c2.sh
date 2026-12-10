#!/usr/bin/env bash
# daihon-check: stuck-same-reason/s2-c2
# def-hash: sha256:7cd7263cf4178d26e8e242fef6bbd018b368b5c35d090663097b3d034fa92f43
# 1 回めは時間の上限、2 回めは「merge しない」で理由が違うので、知らせに「同じ理由」が出ず、止まらない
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
  # 偽の開発役のうち sleep で待っているものを止める
  if [ -f "${T}/pids" ]; then
    while IFS= read -r p; do
      [ -n "${p}" ] && kill "${p}" >/dev/null 2>&1
    done < "${T}/pids"
  fi
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

# daemon-auto-fix s1-c1 の準備 A
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

# 偽の開発役: 2 回めだけ何も変えずに終わり、ほかは sleep 60 で時間の上限まで待つ
cat > "${T}/alt.sh" <<ALT
#!/bin/sh
echo call >> "${T}/calls"
n=\$(wc -l < "${T}/calls" | tr -d ' ')
if [ "\${n}" = "2" ]; then
  echo "KANTOKU_SUMMARY: 何も変えていない"
else
  echo \$\$ >> "${T}/pids"
  exec sleep 60
fi
ALT
printf '%s\n' '{"runs_per_day":10,"run_time":"30s","poll":"1s"}' > "${T}/s/auto-fix.json"

kantoku auto-fix --enable --worker "cmd:sh ${T}/alt.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

has_reason() {
  [ -f .kantoku/notifications.jsonl ] || return 1
  jq -e --arg r "$1" 'select(.data.reason? == $r)' .kantoku/notifications.jsonl >/dev/null 2>&1
}

i=0
while [ "${i}" -lt 120 ]; do
  has_reason merge_blocked && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
cp .kantoku/notifications.jsonl "${T}/n.jsonl" 2>/dev/null || : > "${T}/n.jsonl"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

# 行ごとに data.reason を並べる（読めない行は空）
grep -v '^[[:space:]]*$' "${T}/n.jsonl" > "${T}/nn.jsonl"
: > "${T}/reasons"
while IFS= read -r line; do
  printf '%s\n' "$(printf '%s' "${line}" | jq -r '.data.reason? // empty' 2>/dev/null)" >> "${T}/reasons"
done < "${T}/nn.jsonl"

rt_n="$(grep -cx 'run_time' "${T}/reasons" || true)"
mb_n="$(grep -cx 'merge_blocked' "${T}/reasons" || true)"
ss_n="$(grep -cx 'scenario_stopped' "${T}/reasons" || true)"
[ "${rt_n}" = "1" ] || ng "data.reason が run_time の行がちょうど 1 つでない（${rt_n} 行）"
[ "${mb_n}" = "1" ] || ng "data.reason が merge_blocked の行がちょうど 1 つでない（${mb_n} 行）"
[ "${ss_n}" = "0" ] || ng "data.reason が scenario_stopped の行がある（${ss_n} 行）"

rt_at="$(grep -nx 'run_time' "${T}/reasons" | head -n 1 | cut -d: -f1)"
mb_at="$(grep -nx 'merge_blocked' "${T}/reasons" | head -n 1 | cut -d: -f1)"
if [ -n "${rt_at}" ] && [ -n "${mb_at}" ]; then
  [ "${rt_at}" -lt "${mb_at}" ] || ng "run_time の行が merge_blocked の行より先でない"
fi
for k in run_time merge_blocked; do
  ln="$(grep -nx "${k}" "${T}/reasons" | head -n 1 | cut -d: -f1)"
  [ -n "${ln}" ] || continue
  line="$(sed -n "${ln}p" "${T}/nn.jsonl")"
  case "${line}" in
    *同じ理由*) ng "${k} の行に「同じ理由」がある" ;;
  esac
done

sr_n="$(jq -c 'select(.data.same_reason? == true)' "${T}/nn.jsonl" 2>/dev/null | grep -c . || true)"
[ "${sr_n}" = "0" ] || ng "data.same_reason が true の行がある（${sr_n} 行）"

# st.json
sel='[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0]'
f="$(jq -r "${sel} | .failures // empty" "${T}/st.json" 2>/dev/null)"
[ "${f}" = "2" ] || ng "st.json で session-handoff の failures が 2 でない（${f:-なし}）"
s="$(jq -r "${sel} | .stopped | tostring" "${T}/st.json" 2>/dev/null)"
[ "${s}" = "false" ] || ng "st.json で session-handoff の stopped が false でない（${s:-なし}）"

exit "${fail}"
