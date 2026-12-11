#!/usr/bin/env bash
# daihon-check: daemon-merge-doc-edits/s1-c1
# def-hash: sha256:49aa46e8deaf66f30b2daab67805fcfb466a1bf3c4bfed37ad7fbe325759e590
# 前からある文書（notes.md・docs/usage.md）に行を足しただけの直しは、デーモンが判断を待たずに dev に入れる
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
rm -rf "${H}"

# 準備 D: commit の前に写しへファイルを足す
mkdir -p docs desk tests src
printf '%s\n' '# notes' > notes.md
printf '%s\n' 'use' > docs/usage.md
printf '%s\n' '# agents' > desk/AGENTS.md
printf '%s\n' 'test 1 = 1' > tests/test_cli.sh
printf '%s\n' 'def test_one():' '    assert 1 == 1' > tests/test_math.py
printf '%s\n' 'pub fn one() -> i32 { 1 }' '' '#[cfg(test)]' 'mod tests {' '    #[test]' '    fn one() {' '        assert_eq!(super::one(), 1);' '    }' '}' > src/lib.rs

git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }

cat > "${T}/dev.sh" <<DEV
#!/bin/sh
echo call >> "${T}/calls"
touch fixed.txt
sh "${T}/edit.sh"
echo "KANTOKU_SUMMARY: 直した"
DEV
printf '%s\n' 'echo more >> notes.md; echo more >> docs/usage.md' > "${T}/edit.sh"
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

# 流れ R
kantoku auto-fix --enable --worker "cmd:sh ${T}/dev.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
while [ "${i}" -lt 60 ]; do
  o="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].last.outcome // empty' 2>/dev/null)"
  [ -n "${o}" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon status > "${T}/st.txt" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
[ "${l_out}" = "merged" ] || ng "last.outcome が merged でない（${l_out}）"

n_dec="$(jq -r '(.auto_fix.repos[0].decisions // []) | length' "${T}/st.json" 2>/dev/null)"
[ "${n_dec}" = "0" ] || ng "auto_fix.repos[0].decisions が空でない（${n_dec}）"

l2n="$(git show dev:notes.md 2>/dev/null | sed -n '2p')"
[ "${l2n}" = "more" ] || ng "git show dev:notes.md の 2 行目が more でない（${l2n}）"
l2u="$(git show dev:docs/usage.md 2>/dev/null | sed -n '2p')"
[ "${l2u}" = "more" ] || ng "git show dev:docs/usage.md の 2 行目が more でない（${l2u}）"

C="$(git rev-parse dev 2>/dev/null | cut -c1-7)"
[ -n "${C}" ] || ng "git rev-parse dev が出せない"

nf=".kantoku/notifications.jsonl"
if [ ! -f "${nf}" ]; then
  ng "${nf} が無い"
elif [ -n "${C}" ]; then
  hit="$(jq -R -r --arg c "${C}" '
    select(contains("判断を待たずに") and contains("session-handoff") and contains($c))
    | (fromjson? // empty)
    | select(.data.reason == "merged")
    | select(any(.data.doc_edits[]?; .path == "notes.md" and .added == 1 and .removed == 0))
    | select(any(.data.doc_edits[]?; .path == "docs/usage.md"))
    | "hit"' "${nf}" 2>/dev/null | head -n 1)"
  [ "${hit}" = "hit" ] || ng "知らせに、data.reason が merged で 判断を待たずに・session-handoff・${C} を含み、doc_edits に notes.md（added 1・removed 0）と docs/usage.md がある行が無い"
fi

n_de="$(jq -r '(.auto_fix.repos[0].last.doc_edits // []) | length' "${T}/st.json" 2>/dev/null)"
[ "${n_de}" = "2" ] || ng "last.doc_edits の長さが 2 でない（${n_de}）"
mc="$(jq -r '.auto_fix.repos[0].last.merge_commit // empty' "${T}/st.json" 2>/dev/null)"
if [ -z "${C}" ] || [ "${mc#"${C}"}" = "${mc}" ]; then
  ng "last.merge_commit が ${C} で始まらない（${mc}）"
fi

grep -qF '判断を待たずに' "${T}/st.txt" || ng "kantoku daemon status に 判断を待たずに が無い"
grep -qF 'notes.md' "${T}/st.txt" || ng "kantoku daemon status に notes.md が無い"
if [ -z "${C}" ] || ! grep -qF "${C}" "${T}/st.txt"; then
  ng "kantoku daemon status に ${C} が無い"
fi

exit "${fail}"
