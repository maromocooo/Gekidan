#!/usr/bin/env bash
# daihon-check: daemon-merge-all-auto/s1-c2
# def-hash: sha256:b898bc46fe73fa46f17f6a7858bc3382fd65ca3ba9112c0e5e0b36c1d34d962e
# 担当のシナリオの自動のチェックが全部通った直しは、人の確認やほかのシナリオの検証待ちが残っていても dev に入る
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

# 準備 B（準備 A の git init を -b dev にし、commit の前に user を設定する）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く（commit の前に）
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
rm -rf "${H}"
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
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

# last.outcome が空でなくなるまで最大 60 秒待つ
i=0
while [ "${i}" -lt 60 ]; do
  o="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].last.outcome // empty' 2>/dev/null)"
  [ -n "${o}" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
[ "${l_out}" = "merged" ] || ng "last.outcome が merged でない（${l_out:-なし}）"

l_un_t="$(jq -r '.auto_fix.repos[0].last.unpassed | type' "${T}/st.json" 2>/dev/null)"
l_un_n="$(jq -r '.auto_fix.repos[0].last.unpassed | length' "${T}/st.json" 2>/dev/null)"
if [ "${l_un_t}" != "array" ]; then
  ng "last.unpassed が配列でない（${l_un_t:-なし}）"
elif [ "${l_un_n}" != "0" ]; then
  ng "last.unpassed が空でない: $(jq -c '.auto_fix.repos[0].last.unpassed' "${T}/st.json" 2>/dev/null)"
fi

np="$(git log -1 --format=%P dev 2>/dev/null | wc -w | tr -d ' ')"
[ "${np}" = "2" ] || ng "dev の先頭の親が 2 つでない（${np} 個）"

git ls-tree -r --name-only dev 2>/dev/null | grep -qx 'fixed.txt' || ng "dev に fixed.txt が無い"

exit "${fail}"
