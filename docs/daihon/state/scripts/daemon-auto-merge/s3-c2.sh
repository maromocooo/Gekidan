#!/usr/bin/env bash
# daihon-check: daemon-auto-merge/s3-c2
# def-hash: sha256:c8aea512b38c6910c7a3b0ec21154c5c4e4db5538573b059028c88edb9ac795a
# サブモジュールのあるリポジトリでは、git を書き換えずに fix_left で待ち、サブモジュールの指す先も動かさず、知らせに「サブモジュール」が出る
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

# 小さなリポジトリ $T/sub
mkdir -p "${T}/sub"
( cd "${T}/sub" && git init -q -b dev && printf 'sub\n' > a.txt && git add a.txt \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm sub ) \
  || { echo "NG: \$T/sub の準備ができない"; exit 1; }
subhead="$(git -C "${T}/sub" rev-parse HEAD)"

# 準備 B（commit の前にサブモジュールを足す）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く（commit の前に）
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
rm -rf "${H}"
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  || { echo "NG: git init ができない"; exit 1; }
git -c protocol.file.allow=always submodule add -q "${T}/sub" sub \
  || { echo "NG: git submodule add ができない"; exit 1; }
git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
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

nl="$(git log --oneline dev 2>/dev/null | wc -l | tr -d ' ')"
[ "${nl}" = "1" ] || ng "git log --oneline dev が 1 行でない（${nl} 行）"

[ -e fixed.txt ] || ng "作業中のフォルダに fixed.txt が残っていない"

brl="$(git branch --list 'auto-fix/*' 2>/dev/null)"
[ -z "${brl}" ] || ng "git branch --list 'auto-fix/*' の出力が空でない: $(printf '%s' "${brl}" | tr '\n' ' ')"

sh2="$(git -C sub rev-parse HEAD 2>/dev/null)"
[ "${sh2}" = "${subhead}" ] || ng "git -C sub rev-parse HEAD が \$T/sub の commit と違う（${sh2:-なし} / ${subhead}）"

nf=".kantoku/notifications.jsonl"
hit=""
if [ -f "${nf}" ]; then
  hit="$(jq -R -c 'fromjson? | select(.data.reason? == "fix_left")' "${nf}" 2>/dev/null | grep -F 'サブモジュール' || true)"
fi
[ -n "${hit}" ] || ng "notifications.jsonl に data.reason が fix_left でサブモジュールを含む行が無い"

exit "${fail}"
