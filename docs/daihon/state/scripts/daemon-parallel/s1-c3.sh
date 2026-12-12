#!/usr/bin/env bash
# daihon-check: daemon-parallel/s1-c3
# def-hash: sha256:3ecf89d33df9db5b9d88a552c86553d8c09c1a02c3431ac8f3234a632c16bb2a
# parallel が 2 でも、after でつながった 2 行（handoff-note → session-handoff）は同時に回らない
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

# 準備 P（handoff-note 版）: 一覧に after: session-handoff 付きで足し、詳細を書き、順番待ちに足す
awk '{print} /^### セッション$/{print "- `handoff-note` [P2] @solo-dev: 引き継ぎにひとことを添える"; print "  - after: session-handoff"}' daihon/scenarios.md > "${H}/list.md" && cp "${H}/list.md" daihon/scenarios.md || { echo "NG: 準備 P（一覧）ができない"; exit 1; }
cat > daihon/scenarios/handoff-note.md <<'MD'
---
id: handoff-note
---

## 概要
引き継ぐセッションに、相手が読めるひとことを添えられるようにする。

## 要件
- r1: 引き継ぐときにひとことを渡すと、そのセッションに残る

## ステップ

### Step 1: ひとことを添えて引き継ぐ
- [auto] s1-c1: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` のあと `sample-cli list` を実行する → 出力の行に `demo` がある
  - covers: r1
MD
jq -c '.entries += [{"scenario":"handoff-note","checks":[],"at":"2026-12-06T00:01:00+09:00","reason":"build"}]' daihon/state/fix-queue.json > "${H}/q.json" && cp "${H}/q.json" daihon/state/fix-queue.json || { echo "NG: 準備 P（順番待ち）ができない"; exit 1; }
rm -rf "${H}"
if ! daihon validate >"${T}/validate.out" 2>&1; then
  echo "NG: 準備 P の台本が形式チェックを通らない: $(tail -n 3 "${T}/validate.out" | tr '\n' ' ')"
  exit 1
fi

git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }

# s1-c1 の偽の開発役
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
# s1-c1 と同じ設定
printf '%s\n' '{"runs_per_day":2,"run_time":"60s","poll":"1s","parallel":2}' > "${T}/s/auto-fix.json"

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
  # 期待をもう満たせないと分かったら（start が 3 つ以上、2 つめの start が 1 つめの end より前、
  # 1 つめの end が無いまま 2 つめの start が出た）、待ち切らずに抜ける
  if [ -f "${T}/calls" ]; then
    [ "$(grep -c '^start ' "${T}/calls")" -ge 3 ] && break
    s2w="$(grep '^start ' "${T}/calls" | sed -n 2p | awk '{print $2}')"
    e1w="$(grep '^end ' "${T}/calls" | sed -n 1p | awk '{print $2}')"
    [ -n "${s2w}" ] && [ -z "${e1w}" ] && break
    if [ -n "${s2w}" ] && [ -n "${e1w}" ] && [ "${s2w}" -lt "${e1w}" ]; then
      break
    fi
  fi
  # もう新しく始まらない（回している回が無く、1 日の本数の上限に来たか、順番待ちに残った行が全部止められている）が
  # 2 回続けて見えたら、待ち切らずに抜ける
  kantoku daemon status --json > "${T}/stw.json" 2>/dev/null
  kantoku fix --queue --json > "${T}/qw.json" 2>/dev/null
  idle="$(jq -r --slurpfile q "${T}/qw.json" '
    .auto_fix.repos[0] as $r
    | ([($r.scenarios // [])[] | select(.stopped == true) | .scenario]) as $held
    | if $r == null then "no"
      elif ($r.running == null) and ((($r.runs // []) | length) == 0) and ($r.reason == "daily_limit")
      then "yes"
      elif ($r.running == null) and ((($r.runs // []) | length) == 0)
           and ([($q[0].queue // [])[] | .scenario | select(. as $s | ($held | index($s)) == null)] | length) == 0
      then "yes" else "no" end' "${T}/stw.json" 2>/dev/null)"
  if [ "${idle}" = "yes" ]; then
    idle_n=$(( ${idle_n:-0} + 1 ))
    [ "${idle_n}" -ge 2 ] && break
  else
    idle_n=0
  fi
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ -f "${T}/calls" ] || : > "${T}/calls"
ns="$(grep -c '^start ' "${T}/calls")"
if [ "${ns}" != "2" ]; then
  ng "calls の start の行が 2 つでない（${ns} 個）: $(tr '\n' '|' < "${T}/calls")"
else
  s2t="$(grep '^start ' "${T}/calls" | sed -n 2p | awk '{print $2}')"
  e1t="$(grep '^end ' "${T}/calls" | sed -n 1p | awk '{print $2}')"
  if [ -z "${e1t}" ]; then
    ng "2 つめの start が出たとき 1 つめの end の行が無い（after でつながった 2 行が同時に回った）: $(tr '\n' '|' < "${T}/calls")"
  elif [ "${s2t}" -lt "${e1t}" ]; then
    ng "2 つめの start（${s2t}）が 1 つめの end（${e1t}）より前（after でつながった 2 行が同時に回った）"
  fi
fi

exit "${fail}"
