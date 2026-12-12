#!/usr/bin/env bash
# daihon-check: daemon-parallel/s3-c1
# def-hash: sha256:a0812e3cb0b7e3df3a2455382f6fd3d0293cb6df0c3ab1cef7f860b7af25bfab
# 使用量の上限が 1 本で起きたら、回しているほかの回も止まり、数えずに順番待ちに残り、作業場所が消える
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

# 偽の開発役: 1 回めは 30 秒かけて直す。2 回めからは使用量の上限で終わる
cat > "${T}/lim.sh" <<LIM
#!/bin/sh
if mkdir "${T}/first" 2>/dev/null; then
  echo "start \$(date +%s) \$(pwd -P)" >> "${T}/calls"
  sleep 30
  echo "end \$(date +%s) \$(pwd -P)" >> "${T}/calls"
  echo "KANTOKU_SUMMARY: 直した"
else
  echo "start \$(date +%s) \$(pwd -P)" >> "${T}/calls"
  echo "You've hit your usage limit" >&2
  exit 1
fi
LIM
# s1-c1 の偽の強いモデル（fix-verify-pending の s1-c1 と同じやり方。本文と答えはいつも fail のもの）
mkdir -p "${T}/strong"
cat > "${T}/strong/fake-strong.sh" <<'EOF'
#!/bin/sh
T_DIR=$(cd "$(dirname "$0")" && pwd)
prompt=$(cat)
mkdir -p "${T_DIR}/prompts"
n=$(ls "${T_DIR}/prompts" | wc -l | tr -d ' ')
n=$((n + 1))
printf '%s\n' "${prompt}" > "${T_DIR}/prompts/${n}.txt"
draft=$(printf '%s\n' "${prompt}" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
if [ -n "${draft}" ]; then
  mkdir -p "$(dirname "${draft}")"
  { echo '#!/usr/bin/env bash'
    printf '%s\n' "${prompt}" | grep -E '^# (daihon-check|def-hash):' | head -n 2
    echo "set -euo pipefail; echo 'NG: まだ作っていない'; exit 1"; } > "${draft}"
fi
echo 'KANTOKU_VERIFY_RESULT: failed'
echo 'KANTOKU_VERIFY_CAUSE: product'
echo 'KANTOKU_VERIFY_SUMMARY: fake: まだ作っていない'
EOF
printf '%s\n' '{"runs_per_day":5,"run_time":"60s","poll":"1s","parallel":2}' > "${T}/s/auto-fix.json"

kantoku auto-fix --enable --worker "cmd:sh ${T}/lim.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/strong/fake-strong.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

# .auto_fix.stopped.reason が空でなくなるまで（最大 20 秒）
reason=""
i=0
while [ "${i}" -lt 20 ]; do
  reason="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.stopped.reason // empty' 2>/dev/null)"
  [ -n "${reason}" ] && break
  sleep 1
  i=$((i + 1))
done
# 続けて .auto_fix.repos[0].runs が空になるまで（最大 10 秒）
nr=""
i=0
while [ "${i}" -lt 10 ]; do
  nr="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].runs // []) | length' 2>/dev/null)"
  [ "${nr}" = "0" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 2
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
git -C "${T}/w" worktree list > "${T}/wt.txt" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${reason}" = "agent_limit" ] || ng "20 秒のうちに .auto_fix.stopped.reason が agent_limit にならない（${reason:-なし}）"
[ "${nr}" = "0" ] || ng "止まったあと 10 秒のうちに .auto_fix.repos[0].runs が空にならない（${nr:-読めない} 本）"

# calls: start が 2 つ、end が無い
[ -f "${T}/calls" ] || : > "${T}/calls"
ns="$(grep -c '^start ' "${T}/calls")"
ne="$(grep -c '^end ' "${T}/calls")"
[ "${ns}" = "2" ] || ng "calls の start の行が 2 つでない（${ns} 個）: $(tr '\n' '|' < "${T}/calls")"
[ "${ne}" = "0" ] || ng "calls に end の行がある（${ne} 個。1 回めが止められずに最後まで回った）"

# st.json: scenarios のどれも failures が 0
if ! jq -e '.auto_fix.repos[0].scenarios' "${T}/st.json" >/dev/null 2>&1; then
  ng "st.json に .auto_fix.repos[0].scenarios が無い"
else
  bad="$(jq -r '.auto_fix.repos[0].scenarios | (if type == "object" then to_entries | map(.value + {name: .key}) else . end) | map(select((.failures // 0) != 0)) | map((.scenario // .name // "?") + "=" + (.failures | tostring)) | join(" ")' "${T}/st.json" 2>/dev/null)"
  [ -z "${bad}" ] || ng "st.json の scenarios に failures が 0 でないものがある（${bad}）"
fi

# 順番待ちに session-handoff と archive-note が残る
qj="$(kantoku fix --queue --json 2>/dev/null)"
for s in session-handoff archive-note; do
  printf '%s' "${qj}" | jq -e --arg s "${s}" '[.. | objects | select(.scenario? == $s)] | length > 0' >/dev/null 2>&1 \
    || ng "kantoku fix --queue --json に ${s} の項目が無い"
done

# wt.txt が 1 行
nw="$(wc -l < "${T}/wt.txt" | tr -d ' ')"
[ "${nw}" = "1" ] || ng "wt.txt が 1 行でない（${nw} 行）: $(tr '\n' '|' < "${T}/wt.txt")"

exit "${fail}"
