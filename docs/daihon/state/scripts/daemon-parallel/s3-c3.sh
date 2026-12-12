#!/usr/bin/env bash
# daihon-check: daemon-parallel/s3-c3
# def-hash: sha256:af491ad05821bc1479c4dd51ea8b4d663b12969ec1e7651182d56208b50fa2d7
# 作業中のブランチが dev でないリポジトリでは、parallel が 2 でも登録したフォルダで 1 本だけ回し、作業場所もブランチも作らない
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

git init -q -b main && git config user.name t && git config user.email t@example.invalid \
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
printf '%s\n' '{"runs_per_day":5,"run_time":"60s","poll":"1s","parallel":2}' > "${T}/s/auto-fix.json"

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


# .auto_fix.repos[0].reason が fix_left になるまで（最大 60 秒）
i=0
reason=""
while [ "${i}" -lt 60 ]; do
  reason="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${reason}" = "fix_left" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${reason}" = "fix_left" ] || ng "60 秒のうちに .auto_fix.repos[0].reason が fix_left にならなかった（最後は「${reason}」）"
[ -f "${T}/calls" ] || : > "${T}/calls"
ns="$(grep -c '^start ' "${T}/calls")"
if [ "${ns}" != "1" ]; then
  ng "calls の start の行がちょうど 1 つでない（${ns} 個）: $(tr '\n' '|' < "${T}/calls")"
else
  sp="$(grep '^start ' "${T}/calls" | cut -d' ' -f3-)"
  [ "${sp}" = "${TW_REAL}" ] || ng "start の道「${sp}」が登録したフォルダ「${TW_REAL}」と違う"
fi
nw="$(git -C "${T}/w" worktree list | wc -l | tr -d ' ')"
[ "${nw}" = "1" ] || ng "git worktree list が 1 行でない（${nw} 行）: $(git -C "${T}/w" worktree list | tr '\n' '|')"
br="$(git -C "${T}/w" branch --list 'auto-fix/*')"
[ -z "${br}" ] || ng "git branch --list 'auto-fix/*' が空でない: $(printf '%s' "${br}" | tr '\n' '|')"

exit "${fail}"
