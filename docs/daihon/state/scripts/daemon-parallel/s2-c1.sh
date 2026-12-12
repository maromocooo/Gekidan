#!/usr/bin/env bash
# daihon-check: daemon-parallel/s2-c1
# def-hash: sha256:ad9efaa457bc25e3a89e126eae1d228410cd7114df1628e38f5dbd40ea7ba969
# 回しているあいだに dev が動いても、人の変更は開発役の変更に出ない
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

# 準備 B（daemon-auto-merge の s1-c1。準備 H を含む）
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
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

# 偽の開発役（daemon-parallel の s1-c1 と同じ）
cat > "${T}/slow.sh" <<SLOW
#!/bin/sh
echo "start \$(date +%s) \$(pwd -P)" >> "${T}/calls"
sleep 8
touch "fixed-\$\$.txt"
echo "end \$(date +%s) \$(pwd -P)" >> "${T}/calls"
echo "KANTOKU_SUMMARY: 直した"
SLOW

B="$(git -C "${T}/w" rev-parse dev)"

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

# calls に start の行ができるまで（最大 20 秒）
i=0
while [ "${i}" -lt 20 ]; do
  [ -f "${T}/calls" ] && grep -q '^start ' "${T}/calls" && break
  sleep 1
  i=$((i + 1))
done
if ! { [ -f "${T}/calls" ] && grep -q '^start ' "${T}/calls"; }; then
  echo "NG: 20 秒のうちに calls に start の行ができない（開発役が呼ばれない）"
  exit 1
fi

# 人が登録したフォルダで dev に入れた、に見立てる
( cd "${T}/w" && echo other > other.txt && git add other.txt && git commit -qm other ) \
  || { echo "NG: 登録したフォルダで other.txt の commit ができない"; exit 1; }

# last.outcome が空でなくなるまで（最大 60 秒）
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
[ "${l_out}" = "merged" ] || ng "st.json の .auto_fix.repos[0].last.outcome が merged でない（${l_out}）"
nd="$(jq -r '(.auto_fix.repos[0].decisions // []) | length' "${T}/st.json" 2>/dev/null)"
[ "${nd}" = "0" ] || ng "st.json の .auto_fix.repos[0].decisions が空でない（${nd} 個）"

np="$(git log -1 --format=%P dev 2>/dev/null | wc -w | tr -d ' ')"
[ "${np}" = "2" ] || ng "dev の先頭の親が 2 つでない（${np} 個）"

tree="$(git ls-tree -r --name-only dev 2>/dev/null)"
printf '%s\n' "${tree}" | grep -qx 'other.txt' || ng "dev に other.txt が無い"
printf '%s\n' "${tree}" | grep -Eq '^fixed-[^/]*\.txt$' || ng "dev に fixed- で始まる .txt のファイルが無い"

nf=".kantoku/notifications.jsonl"
if [ ! -f "${nf}" ]; then
  ng "${nf} が無い"
else
  grep -F 'session-handoff' "${nf}" > "${T}/sh-lines.jsonl" || true
  found=0
  while IFS= read -r line; do
    r="$(printf '%s' "${line}" | jq -r '.data.reason // empty' 2>/dev/null)"
    [ "${r}" = "merged" ] || continue
    found=1
    base="$(printf '%s' "${line}" | jq -r '.data.base // empty' 2>/dev/null)"
    moved="$(printf '%s' "${line}" | jq -r 'if (.data | has("dev_moved")) then (.data.dev_moved | tostring) else "" end' 2>/dev/null)"
    [ "${base}" = "${B}" ] || ng "merged の知らせの data.base が B（${B}）でない（${base}）"
    [ "${moved}" = "true" ] || ng "merged の知らせの data.dev_moved が true でない（${moved}）"
    case "${line}" in
      *other.txt*) ng "merged の知らせに other.txt がある（人の変更が開発役の変更に出た）" ;;
    esac
  done < "${T}/sh-lines.jsonl"
  [ "${found}" = "1" ] || ng "知らせに data.reason が merged で session-handoff を含む行が無い"
fi

# 判断待ちの発見に other.txt が無い（status の decisions が指す発見と、選択肢のある発見）
for f in $(jq -r '(.auto_fix.repos[0].decisions // [])[] | .finding // empty' "${T}/st.json" 2>/dev/null); do
  if [ -f "daihon/state/findings/${f}.json" ] && grep -qF 'other.txt' "daihon/state/findings/${f}.json"; then
    ng "判断待ちの発見 ${f} に other.txt がある"
  fi
done
if [ -d daihon/state/findings ]; then
  for fp in daihon/state/findings/*.json; do
    [ -f "${fp}" ] || continue
    jq -e '(.choices // []) | length > 0' "${fp}" >/dev/null 2>&1 || continue
    grep -qF 'other.txt' "${fp}" && ng "判断待ちの発見 $(basename "${fp}") に other.txt がある"
  done
fi

exit "${fail}"
