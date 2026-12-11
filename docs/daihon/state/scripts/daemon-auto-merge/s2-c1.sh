#!/usr/bin/env bash
# daihon-check: daemon-auto-merge/s2-c1
# def-hash: sha256:d5c96c950335e017c5085a3a7f2dbe30ca8533e96fc1afd33d48e68fb3e36f98
# 判定が merge してよいでも、開発役が前からある文書（notes.md）を変えたら入れずに、オーナーの判断待ち（3 つの選択肢つき）にする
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

# 準備 B（準備 A の git init を -b dev にし、commit の前に user を設定する）。commit の前に notes.md を足し、.daihon.toml に [auto_merge] doc_edits = false を足す
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
printf '%s\n' '# notes' > "${T}/w/notes.md"
# 文書だけの直しを今までどおり判断待ちにする（daemon-merge-doc-edits）
printf '%s\n' '[auto_merge]' 'doc_edits = false' >> "${T}/w/.daihon.toml"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く（commit の前に）
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
rm -rf "${H}"
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }

# 偽の開発役（前からある文書 notes.md を書き足す）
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

# decisions の長さが 1 になるまで最大 60 秒待つ
i=0
while [ "${i}" -lt 60 ]; do
  n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
  [ "${n}" = "1" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

F="$(jq -r '.auto_fix.repos[0].decisions[0].finding // empty' "${T}/st.json" 2>/dev/null)"

d_sc="$(jq -r '.auto_fix.repos[0].decisions[0].scenario // empty' "${T}/st.json" 2>/dev/null)"
[ "${d_sc}" = "session-handoff" ] || ng "decisions[0].scenario が session-handoff でない（${d_sc:-なし}）"
d_br="$(jq -r '.auto_fix.repos[0].decisions[0].branch // empty' "${T}/st.json" 2>/dev/null)"
[ "${d_br}" = "auto-fix/session-handoff" ] || ng "decisions[0].branch が auto-fix/session-handoff でない（${d_br:-なし}）"
l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
[ "${l_out}" = "decision" ] || ng "last.outcome が decision でない（${l_out:-なし}）"
f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .failures][0] // empty' "${T}/st.json" 2>/dev/null)"
[ "${f}" = "0" ] || ng "st.json で session-handoff の failures が 0 でない（${f:-なし}）"

nl="$(git log --oneline dev 2>/dev/null | wc -l | tr -d ' ')"
[ "${nl}" = "1" ] || ng "git log --oneline dev が 1 行でない（${nl} 行）"

notes="$(cat notes.md 2>/dev/null)"
[ "${notes}" = "# notes" ] || ng "notes.md が # notes の 1 行のままでない（$(printf '%s' "${notes}" | tr '\n' '|')）"

other="$(git status --porcelain | grep -v '^.. \.kantoku/' | grep -v '^.. daihon/state/' || true)"
[ -z "${other}" ] || ng "git status に .kantoku/ と daihon/state/ のどちらでも始まらない行がある: $(printf '%s' "${other}" | tr '\n' ' ')"

if [ -z "${F}" ]; then
  ng "decisions[0].finding が無い"
else
  ff="daihon/state/findings/${F}.json"
  if [ ! -f "${ff}" ]; then
    ng "${ff} が無い"
  else
    k="$(jq -r '.kind // empty' "${ff}" 2>/dev/null)"
    [ "${k}" = "stuck" ] || ng "判断待ちの発見の kind が stuck でない（${k:-なし}）"
    s="$(jq -r '.scenario // empty' "${ff}" 2>/dev/null)"
    [ "${s}" = "session-handoff" ] || ng "判断待ちの発見の scenario が session-handoff でない（${s:-なし}）"
    txt="$(jq -r '(.summary // "") + " " + (.detail // "")' "${ff}" 2>/dev/null)"
    printf '%s' "${txt}" | grep -qF 'notes.md' || ng "判断待ちの発見の summary と detail に notes.md が無い"
    printf '%s' "${txt}" | grep -qF 'auto-fix/session-handoff' || ng "判断待ちの発見の summary と detail に auto-fix/session-handoff が無い"
    labels="$(jq -r '[.choices[]?.label] | join("|")' "${ff}" 2>/dev/null)"
    [ "${labels}" = "dev に入れる|修正ループの順番待ちに戻す|このシナリオを止める" ] || ng "choices の label の並びが違う（${labels:-なし}）"
    nh="$(jq -r '[.choices[]? | select((.hint // "") != "")] | length' "${ff}" 2>/dev/null)"
    nc="$(jq -r '[.choices[]?] | length' "${ff}" 2>/dev/null)"
    { [ "${nc}" = "3" ] && [ "${nh}" = "3" ]; } || ng "choices の 3 つとも hint が空でない、になっていない（hint あり ${nh:-0} / ${nc:-0}）"
  fi
fi

nf=".kantoku/notifications.jsonl"
hit=""
if [ -f "${nf}" ]; then
  hit="$(jq -R -r 'fromjson? | select(.data.reason? == "owner_decision") | tostring' "${nf}" 2>/dev/null | grep -F 'session-handoff' || true)"
fi
[ -n "${hit}" ] || ng ".kantoku/notifications.jsonl に data.reason が owner_decision で session-handoff を含む行が無い"

ncalls=0
[ -f "${T}/calls" ] && ncalls="$(wc -l < "${T}/calls" | tr -d ' ')"
[ "${ncalls}" = "1" ] || ng "\$T/calls がちょうど 1 行でない（${ncalls} 行）"

exit "${fail}"
