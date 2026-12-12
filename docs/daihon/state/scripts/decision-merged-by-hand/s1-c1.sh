#!/usr/bin/env bash
# daihon-check: decision-merged-by-hand/s1-c1
# def-hash: sha256:fb6cf6633ca9b81ffe22467825df3358624f111fe8fd5af7a672833785c149ce
# daemon-auto-merge の s2-c1 と同じ準備と流れで判断待ちを置かせ、写しで判断待ちのブランチを手で dev に merge し、
# デーモンが判断待ちを自分で外し（git は書き換えず）、merged_by_hand の知らせを 1 回だけ出すことを確かめる
set -u

ROOT="$(pwd)"
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "エージェントの目印（DAIHON_AGENT）がある環境では kantoku auto-fix --enable が断るので確かめられない"
  exit 77
fi
for c in jq git awk; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が無いので確かめられない"; exit 77; }
done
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
trap 'exit 1' INT TERM

# ---- 準備（daemon-auto-merge の s2-c1 と同じ。notes.md、.daihon.toml の [auto_merge] doc_edits = false、準備 H）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
printf '%s\n' '# notes' > "${T}/w/notes.md"
printf '%s\n' '[auto_merge]' 'doc_edits = false' >> "${T}/w/.daihon.toml"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
rm -rf "${H}"
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }

# ---- 偽の開発役（前からある文書 notes.md を書き足す）
cat > "${T}/doc.sh" <<DOC
#!/bin/sh
echo call >> "${T}/calls"
touch fixed.txt
echo more >> notes.md
echo "KANTOKU_SUMMARY: notes.md を書き足した"
DOC
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

kantoku auto-fix --enable --worker "cmd:sh ${T}/doc.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

# ---- 判断待ちが置かれるまで（最大 60 秒）待つ。デーモンは止めない
i=0; n=""
while [ "${i}" -lt 60 ]; do
  n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
  [ "${n}" = "1" ] && break
  sleep 1
  i=$((i + 1))
done
if [ "${n}" != "1" ]; then
  echo "NG: 準備の流れで判断待ちが置かれない（decisions の長さ ${n:-なし}）"
  exit 1
fi

# ---- 人が手で dev に入れた、に見立てる
if ! git merge --no-ff --no-edit auto-fix/session-handoff >"${T}/merge.out" 2>&1; then
  echo "NG: git merge --no-ff --no-edit auto-fix/session-handoff が失敗した: $(tail -n 3 "${T}/merge.out" | tr '\n' ' ')"
  exit 1
fi
M="$(git -C "${T}/w" rev-parse dev)"

# ---- decisions が空になるまで（最大 20 秒）待つ
emptied=0
i=0
while [ "${i}" -lt 20 ]; do
  n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].decisions // [1]) | length' 2>/dev/null)"
  if [ "${n}" = "0" ]; then emptied=1; break; fi
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${emptied}" = "1" ] || ng "手で merge してから 20 秒のうちに decisions が空にならない（長さ ${n:-なし}）"

now="$(git rev-parse dev 2>/dev/null)"
[ "${now}" = "${M}" ] || ng "git rev-parse dev が手で merge した commit と違う（デーモンが git を書き換えた: ${M} → ${now:-なし}）"

nf=".kantoku/notifications.jsonl"
nhit=0
if [ -f "${nf}" ]; then
  nhit="$(jq -R -r 'fromjson? | select(.data.reason? == "merged_by_hand" and .data.branch? == "auto-fix/session-handoff") | (.body // "") | tostring | gsub("\n"; " ")' "${nf}" 2>/dev/null | grep -cF '手で dev に入った' || true)"
fi
[ "${nhit}" = "1" ] || ng ".kantoku/notifications.jsonl に data.reason が merged_by_hand・data.branch が auto-fix/session-handoff・本文に「手で dev に入った」の行がちょうど 1 つでない（${nhit:-0} 行）"

l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
[ "${l_out}" = "merged" ] || ng "st.json の last.outcome が merged でない（${l_out:-なし}）"
stp="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .stopped | tostring][0] // "なし"' "${T}/st.json" 2>/dev/null)"
[ "${stp}" = "false" ] || ng "st.json で session-handoff の stopped が false でない（${stp:-なし}）"

ncalls=0
[ -f "${T}/calls" ] && ncalls="$(wc -l < "${T}/calls" | tr -d ' ')"
[ "${ncalls}" = "1" ] || ng "\$T/calls が 1 行のままでない（${ncalls} 行）"

exit "${fail}"
