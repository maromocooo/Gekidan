#!/usr/bin/env bash
# daihon-check: daemon-parallel/s3-c2
# def-hash: sha256:365d2a6171826130bf25026c398b4c0b7be1f27e519a79d473d89e7b6fb8f7b2
# 1 日の本数の上限（1）に来たら、parallel が 2 でも新しく始めない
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

# 準備 B（daemon-auto-merge の s1-c1）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }

# 準備 P: 一覧に archive-note を足し、詳細を書き、順番待ちに足す
awk '{print} /^### セッション$/{print "- `archive-note` [P2] @solo-dev: 片づけたセッションにひとことを残す"}' daihon/scenarios.md > "${H}/list.md" && cp "${H}/list.md" daihon/scenarios.md || { echo "NG: 準備 P（一覧）ができない"; exit 1; }
cat > daihon/scenarios/archive-note.md <<'MD'
---
id: archive-note
---

## 概要
片づけたセッションに、あとで読めるひとことを残せるようにする。

## 要件
- r1: 片づけるときにひとことを渡すと、そのセッションに残る

## ステップ

### Step 1: ひとことを残して片づける
- [auto] s1-c1: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` のあと `sample-cli list` を実行する → 出力の行に `demo` がある
  - covers: r1
MD
jq -c '.entries += [{"scenario":"archive-note","checks":[],"at":"2026-12-06T00:01:00+09:00","reason":"build"}]' daihon/state/fix-queue.json > "${H}/q.json" && cp "${H}/q.json" daihon/state/fix-queue.json || { echo "NG: 準備 P（順番待ち）ができない"; exit 1; }
rm -rf "${H}"
if ! daihon validate >"${T}/validate.out" 2>&1; then
  echo "NG: 準備 P の台本が形式チェックを通らない: $(tail -n 3 "${T}/validate.out" | tr '\n' ' ')"
  exit 1
fi

git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }
TW_REAL="$(cd "${T}/w" && pwd -P)"

# 偽の開発役（s1-c1 と同じ）
cat > "${T}/slow.sh" <<SLOW
#!/bin/sh
echo "start \$(date +%s) \$(pwd -P)" >> "${T}/calls"
sleep 8
touch "fixed-\$\$.txt"
echo "end \$(date +%s) \$(pwd -P)" >> "${T}/calls"
echo "KANTOKU_SUMMARY: 直した"
SLOW
printf '%s\n' '{"runs_per_day":1,"run_time":"60s","poll":"1s","parallel":2}' > "${T}/s/auto-fix.json"

kantoku auto-fix --enable --worker "cmd:sh ${T}/slow.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

# .auto_fix.repos[0].reason が daily_limit になるまで（最大 60 秒）
i=0
reason=""
while [ "${i}" -lt 60 ]; do
  reason="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${reason}" = "daily_limit" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ -f "${T}/calls" ] || : > "${T}/calls"
ns="$(grep -c '^start ' "${T}/calls")"
[ "${ns}" = "1" ] || ng "calls の start の行がちょうど 1 つでない（${ns} 個。60 秒の待ちの最後の reason=${reason}）: $(tr '\n' '|' < "${T}/calls")"
rt="$(jq -r '.auto_fix.runs_today // empty' "${T}/st.json" 2>/dev/null)"
[ "${rt}" = "1" ] || ng "st.json の .auto_fix.runs_today が 1 でない（${rt}）"

exit "${fail}"
