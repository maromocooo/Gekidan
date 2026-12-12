#!/usr/bin/env bash
# daihon-check: daemon-parallel/s1-c1
# def-hash: sha256:cc972b743eb75952309e00cb5f0d10691d64a4218bef9f084e423585ef748a73
# 待ち合わない 2 本が、別々の作業場所で同時に回る（登録したフォルダは変わらない）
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
printf '%s\n' '{"runs_per_day":2,"run_time":"60s","poll":"1s","parallel":2}' > "${T}/s/auto-fix.json"

H0="$(git -C "${T}/w" rev-parse HEAD)"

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

# runs の長さが 2 になるまで（最大 20 秒）
i=0
while [ "${i}" -lt 20 ]; do
  n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].runs // []) | length' 2>/dev/null)"
  [ "${n}" = "2" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null
cp "${T}/w/.kantoku/auto-fix-running.json" "${T}/run.json" 2>/dev/null
git -C "${T}/w" status --porcelain > "${T}/g1.txt" 2>/dev/null
git -C "${T}/w" rev-parse HEAD > "${T}/h1.txt" 2>/dev/null

# st1.json の runs が 2 本でなければ、scenario を並べた期待は満たせないので、ここで落とす
n1="$(jq -r '(.auto_fix.repos[0].runs // []) | length' "${T}/st1.json" 2>/dev/null)"
if [ "${n1}" != "2" ]; then
  par="$(jq -r '.auto_fix.limits.parallel // empty' "${T}/st1.json" 2>/dev/null)"
  echo "NG: 20 秒のうちに .auto_fix.repos[0].runs の長さが 2 にならず、st1.json の runs が ${n1} 本（limits.parallel=${par}）。2 本が同時に回っていない"
  exit 1
fi

# end が 2 行になり、runs が空になるまで（最大 60 秒）
i=0
while [ "${i}" -lt 60 ]; do
  ne=0
  [ -f "${T}/calls" ] && ne="$(grep -c '^end ' "${T}/calls")"
  n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].runs // []) | length' 2>/dev/null)"
  [ "${ne}" = "2" ] && [ "${n}" = "0" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st2.json" 2>/dev/null
git -C "${T}/w" worktree list > "${T}/wt.txt" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

# calls: start が 2 つ、道が互いに違い、どちらも登録したフォルダと違う。2 つめの start が 1 つめの end より前
[ -f "${T}/calls" ] || : > "${T}/calls"
ns="$(grep -c '^start ' "${T}/calls")"
if [ "${ns}" != "2" ]; then
  ng "calls の start の行が 2 つでない（${ns} 個）: $(tr '\n' '|' < "${T}/calls")"
else
  s1t="$(grep '^start ' "${T}/calls" | sed -n 1p | awk '{print $2}')"
  s2t="$(grep '^start ' "${T}/calls" | sed -n 2p | awk '{print $2}')"
  p1="$(grep '^start ' "${T}/calls" | sed -n 1p | cut -d' ' -f3-)"
  p2="$(grep '^start ' "${T}/calls" | sed -n 2p | cut -d' ' -f3-)"
  [ "${p1}" != "${p2}" ] || ng "2 つの start の道が同じ（${p1}）"
  [ "${p1}" != "${TW_REAL}" ] || ng "1 つめの start の道が登録したフォルダと同じ"
  [ "${p2}" != "${TW_REAL}" ] || ng "2 つめの start の道が登録したフォルダと同じ"
  e1t="$(grep '^end ' "${T}/calls" | sed -n 1p | awk '{print $2}')"
  if [ -z "${e1t}" ]; then
    ng "calls に end の行が無い"
  elif [ "${s2t}" -ge "${e1t}" ]; then
    ng "2 つめの start（${s2t}）が 1 つめの end（${e1t}）より前でない（同時に回っていない）"
  fi
fi

# st1.json
par="$(jq -r '.auto_fix.limits.parallel // empty' "${T}/st1.json" 2>/dev/null)"
[ "${par}" = "2" ] || ng "st1.json の .auto_fix.limits.parallel が 2 でない（${par}）"
scs="$(jq -r '(.auto_fix.repos[0].runs // [])[] | .scenario' "${T}/st1.json" 2>/dev/null | sort | tr '\n' ' ')"
[ "${scs}" = "archive-note session-handoff " ] || ng "st1.json の runs の scenario が archive-note と session-handoff でない（${scs}）"
nwt="$(jq -r '[(.auto_fix.repos[0].runs // [])[] | select(.worktree == null)] | length' "${T}/st1.json" 2>/dev/null)"
[ "${nwt}" = "0" ] || ng "st1.json の runs に worktree が null の回がある（${nwt} 個）"

# run.json
if [ ! -s "${T}/run.json" ]; then
  ng "回しているあいだ auto-fix-running.json が無かった"
else
  rn="$(jq -r '(.runs // []) | length' "${T}/run.json" 2>/dev/null)"
  [ "${rn}" = "2" ] || ng "run.json の .runs の長さが 2 でない（${rn}）"
  rs="$(jq -r '.scenario // empty' "${T}/run.json" 2>/dev/null)"
  case "${rs}" in
    archive-note|session-handoff) ;;
    *) ng "run.json の .scenario が archive-note か session-handoff でない（${rs}）" ;;
  esac
fi

# g1.txt と h1.txt
other="$(grep -v '^.. \.kantoku/' "${T}/g1.txt" || true)"
[ -z "${other}" ] || ng "g1.txt に .kantoku/ で始まらない行がある: $(printf '%s' "${other}" | tr '\n' ' ')"
h1="$(cat "${T}/h1.txt" 2>/dev/null)"
[ "${h1}" = "${H0}" ] || ng "h1.txt が H0 と違う（回しているあいだ HEAD が動いた）"

# st2.json
rt="$(jq -r '.auto_fix.runs_today // empty' "${T}/st2.json" 2>/dev/null)"
[ "${rt}" = "2" ] || ng "st2.json の .auto_fix.runs_today が 2 でない（${rt}）"

# wt.txt
nw="$(wc -l < "${T}/wt.txt" | tr -d ' ')"
[ "${nw}" = "1" ] || ng "wt.txt が 1 行でない（${nw} 行）"

# ブランチと知らせ
git rev-parse --verify -q auto-fix/archive-note >/dev/null 2>&1 || ng "ブランチ auto-fix/archive-note が無い"
nf=".kantoku/notifications.jsonl"
if [ ! -f "${nf}" ]; then
  ng "${nf} が無い"
else
  grep -qF 'archive-note' "${nf}" || ng "知らせに archive-note を含む行が無い"
  grep -qF 'session-handoff' "${nf}" || ng "知らせに session-handoff を含む行が無い"
fi

exit "${fail}"
