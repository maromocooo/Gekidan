#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s1-c4
# def-hash: sha256:faf339a85d67f2cecb63b563cd7851e2c4996f8fb1955d967fda3625cad64184
# commit していない変更があれば dirty で待ち、変更は戻さない。戻されたら自動で続く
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

# 準備 A
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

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

# commit していない変更を作る
printf '# local edit\n' >> .daihon.toml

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
st=""
while [ "${i}" -lt 15 ]; do
  st="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].state // empty' 2>/dev/null)"
  [ "${st}" = "waiting" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null

fail=0
ng() { echo "NG: $*"; fail=1; }

r_reason="$(jq -r '.auto_fix.repos[0].reason // empty' "${T}/st1.json" 2>/dev/null)"
[ "${r_reason}" = "dirty" ] || ng "st1.json の repos[0].reason が dirty でない（${r_reason}）"
[ -e "${T}/calls" ] && ng "待っているあいだに calls ができた（開発役が呼ばれた）"
last_line="$(tail -n 1 .daihon.toml)"
[ "${last_line}" = "# local edit" ] || ng ".daihon.toml の最後の行が # local edit でない（戻された: ${last_line}）"

# 変更を戻す
git checkout -- .daihon.toml || ng "git checkout -- .daihon.toml ができない"

i=0
while [ "${i}" -lt 20 ]; do
  [ -e "${T}/calls" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

[ -e "${T}/calls" ] || ng "変更を戻して 20 秒待っても calls ができない"

nn=0
if [ -f .kantoku/notifications.jsonl ]; then
  nn="$(jq -R -c 'fromjson? | select(.data.reason? == "dirty")' .kantoku/notifications.jsonl 2>/dev/null | wc -l | tr -d ' ')"
fi
[ "${nn}" = "1" ] || ng "notifications.jsonl の data.reason が dirty の行がちょうど 1 つでない（${nn} 行）"

exit "${fail}"
