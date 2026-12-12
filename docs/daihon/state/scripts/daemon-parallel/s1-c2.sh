#!/usr/bin/env bash
# daihon-check: daemon-parallel/s1-c2
# def-hash: sha256:dd97875e5b60e8457e97881e8c827fa78869f5ebc68bade88722ed05039db650
# parallel が無いとき（上限 1）は 1 本ずつ回り、どちらも登録したフォルダではなく作業場所で回る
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

# 偽の開発役
cat > "${T}/slow.sh" <<SLOW
#!/bin/sh
echo "start \$(date +%s) \$(pwd -P)" >> "${T}/calls"
sleep 8
touch "fixed-\$\$.txt"
echo "end \$(date +%s) \$(pwd -P)" >> "${T}/calls"
echo "KANTOKU_SUMMARY: 直した"
SLOW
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
printf '%s\n' '{"runs_per_day":5,"run_time":"60s","poll":"1s"}' > "${T}/s/auto-fix.json"

kantoku auto-fix --enable --worker "cmd:sh ${T}/slow.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/strong/fake-strong.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

# $T/calls の end の行が 2 つになるまで（最大 90 秒）
i=0
while [ "${i}" -lt 90 ]; do
  ne=0
  [ -f "${T}/calls" ] && ne="$(grep -c '^end ' "${T}/calls")"
  [ "${ne}" -ge 2 ] && break
  # 期待をもう満たせないと分かったら（start の道が登録したフォルダ、start が 3 つ以上、
  # 2 つめの start が 1 つめの end より前）、待ち切らずに抜ける
  if [ -f "${T}/calls" ]; then
    grep '^start ' "${T}/calls" | cut -d' ' -f3- | grep -qxF "${TW_REAL}" && break
    [ "$(grep -c '^start ' "${T}/calls")" -ge 3 ] && break
    s2w="$(grep '^start ' "${T}/calls" | sed -n 2p | awk '{print $2}')"
    e1w="$(grep '^end ' "${T}/calls" | sed -n 1p | awk '{print $2}')"
    if [ -n "${s2w}" ] && [ -n "${e1w}" ] && [ "${s2w}" -lt "${e1w}" ]; then
      break
    fi
  fi
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ -f "${T}/calls" ] || : > "${T}/calls"
# 2 つの start の道は、どちらも登録したフォルダと違う（出た start の行は全部見る）
k=0
while IFS= read -r line; do
  k=$((k + 1))
  p="$(printf '%s\n' "${line}" | cut -d' ' -f3-)"
  [ "${p}" != "${TW_REAL}" ] || ng "${k} 個めの start の道が登録したフォルダ（\$T/w）と同じで、作業場所で回っていない"
done <<LINES
$(grep '^start ' "${T}/calls")
LINES
ns="$(grep -c '^start ' "${T}/calls")"
if [ "${ns}" != "2" ]; then
  ng "calls の start の行が 2 つでない（${ns} 個）: $(tr '\n' '|' < "${T}/calls")"
else
  s2t="$(grep '^start ' "${T}/calls" | sed -n 2p | awk '{print $2}')"
  e1t="$(grep '^end ' "${T}/calls" | sed -n 1p | awk '{print $2}')"
  if [ -z "${e1t}" ]; then
    ng "calls に end の行が無い"
  elif [ "${s2t}" -lt "${e1t}" ]; then
    ng "2 つめの start（${s2t}）が 1 つめの end（${e1t}）より前（1 本ずつ回っていない）"
  fi
fi

exit "${fail}"
