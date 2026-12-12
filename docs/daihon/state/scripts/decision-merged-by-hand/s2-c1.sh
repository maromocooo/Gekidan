#!/usr/bin/env bash
# daihon-check: decision-merged-by-hand/s2-c1
# def-hash: sha256:a0d88bfebc3dac99569b9cfedd4dab234462bc3245a70ad4af0298cbfec2c78a
# s1-c1 と同じ準備と流れで判断待ちを置かせ、写しの triage.md でその発見を仕分けて commit し、
# 様子に triaged と外すコマンドが出ること、kantoku auto-fix --release で判断待ちが外れてまた回ること、ブランチが残ることを確かめる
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

# ---- 準備（s1-c1 と同じ。notes.md、.daihon.toml の [auto_merge] doc_edits = false、準備 H）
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

# ---- 判断待ちが置かれるまで（最大 60 秒）待つ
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

# ---- 判断待ちの発見を控え、写しの triage.md で仕分ける
F="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].decisions[0].finding')"
if [ -z "${F}" ] || [ "${F}" = "null" ]; then
  echo "NG: 判断待ちの finding が取れない（${F:-なし}）"
  exit 1
fi
tf="${T}/w/daihon/triage.md"
if [ -s "${tf}" ] && [ -n "$(tail -c 1 "${tf}")" ]; then
  printf '\n' >> "${tf}"
fi
printf '%s\n' "- \`${F}\` [declined]: 試しの仕分け" >> "${tf}"
# Sakka が仕分けを書いて commit する、ふだんの流れに見立てる
if ! (cd "${T}/w" && git add daihon/triage.md && git -c user.name=t -c user.email=t@example.invalid commit -q -m 試しの仕分け) >"${T}/tcommit.out" 2>&1; then
  echo "NG: 仕分けの commit ができない: $(tail -n 3 "${T}/tcommit.out" | tr '\n' ' ')"
  exit 1
fi

sleep 3
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null
kantoku daemon status > "${T}/st1.txt" 2>"${T}/st1.err"

# ---- 止めを外すコマンドで判断待ちを外す
(cd "${T}/w" && kantoku auto-fix --release session-handoff > "${T}/rel.txt" 2>"${T}/rel.err"; echo "exit=$?" >> "${T}/rel.txt")

# ---- $T/calls が 2 行になるまで（最大 30 秒）待つ
ncalls=0
i=0
while [ "${i}" -lt 30 ]; do
  ncalls=0
  [ -f "${T}/calls" ] && ncalls="$(wc -l < "${T}/calls" | tr -d ' ')"
  [ "${ncalls}" -ge 2 ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

tri="$(jq -r '.auto_fix.repos[0].decisions[0].triaged | tostring' "${T}/st1.json" 2>/dev/null)"
[ "${tri}" = "true" ] || ng "st1.json の .auto_fix.repos[0].decisions[0].triaged が true でない（${tri:-なし}）"

grep -F 'session-handoff' "${T}/st1.txt" | grep -qF 'kantoku auto-fix --release session-handoff' \
  || ng "st1.txt に session-handoff と kantoku auto-fix --release session-handoff を含む行が無い"

grep -qxF 'exit=0' "${T}/rel.txt" || ng "rel.txt に exit=0 が無い（$(grep '^exit=' "${T}/rel.txt" | tail -n 1)）"
grep -qF '判断待ちを外しました' "${T}/rel.txt" || ng "rel.txt に「判断待ちを外しました」が無い"
grep -qF 'auto-fix/session-handoff' "${T}/rel.txt" || ng "rel.txt に auto-fix/session-handoff が無い"

[ "${ncalls}" -ge 2 ] || ng "\$T/calls が 30 秒のうちに 2 行にならない（${ncalls} 行。また回っていない）"

git rev-parse --verify -q auto-fix/session-handoff >/dev/null || ng "auto-fix/session-handoff のブランチが残っていない"

exit "${fail}"
