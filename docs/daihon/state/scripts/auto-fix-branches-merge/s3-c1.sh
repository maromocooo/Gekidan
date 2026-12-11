#!/usr/bin/env bash
# daihon-check: auto-fix-branches-merge/s3-c1
# def-hash: sha256:0090832d39700003ba576e1165a74093360bbf9dcec9979a541aee1e2f44fb50
# 準備 M に、session-handoff を after で待つ handoff-note を足して判断待ちを置かせ、
# handoff-note が回り始めず、デーモンの様子に判断待ちを待っていると出て、知らせは書かれないことを確かめる
set -u

ROOT="$(pwd)"
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "エージェントの目印（DAIHON_AGENT）がある環境では kantoku auto-fix --enable が断るので確かめられない"
  exit 77
fi
for c in jq git awk; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が無いので確かめられない"; exit 77; }
done
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -x "${ROOT}/.tools/bin/daihon" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku・daihon か Daihon/examples/v2 が無いので確かめられない"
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

# ---- 準備 M（daemon-auto-merge の s2-c1 と同じ）に handoff-note を足す ----
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
printf '%s\n' '# notes' > "${T}/w/notes.md"
printf '%s\n' '[auto_merge]' 'doc_edits = false' >> "${T}/w/.daihon.toml"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }

# commit の前に: 一覧に handoff-note（after: session-handoff）を足し、詳細を書き、順番待ちの末尾に足す
awk '{print} !done && $0 == "### セッション" {print "- `handoff-note` [P2] @solo-dev: 引き継ぎにひとことを添える"; print "  - after: session-handoff"; done=1}' daihon/scenarios.md > "${H}/list.md" \
  && grep -qF '`handoff-note`' "${H}/list.md" && cp "${H}/list.md" daihon/scenarios.md \
  || { echo "NG: 写しの一覧に handoff-note を足せない（### セッション の行が無い）"; exit 1; }
cat > daihon/scenarios/handoff-note.md <<'MD'
---
id: handoff-note
---

## 概要
引き継ぐときに、ひとことのメモを添えられる。

## 要件
- r1: 引き継ぐときにメモを添えられる

## ステップ

### Step 1: メモを添えて引き継ぐ
- [auto] s1-c1: `sample-cli init demo` のあと `sample-cli handoff demo --target laptop` を実行する → 終了コード 0 で終わる
  - covers: r1
MD
jq -c '.entries += [{"scenario":"handoff-note","checks":[],"at":"2026-12-06T00:01:00+09:00","reason":"build"}]' daihon/state/fix-queue.json > "${H}/q.json" && cp "${H}/q.json" daihon/state/fix-queue.json \
  || { echo "NG: fix-queue.json に handoff-note を足せない"; exit 1; }
rm -rf "${H}"
if ! daihon validate > "${T}/validate.out" 2>&1; then
  echo "NG: 足した handoff-note で形式チェックが通らない: $(grep -m 3 'エラー' "${T}/validate.out" | tr '\n' ' ')"
  exit 1
fi
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git commit -qm base \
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
i=0
while [ "${i}" -lt 60 ]; do
  n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
  [ "${n}" = "1" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 5
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon status > "${T}/st.txt" 2>&1
kantoku daemon stop >/dev/null 2>&1

# ---- 確かめる ----
fail=0
ng() { echo "NG: $*"; fail=1; }

nc="$( [ -f "${T}/calls" ] && wc -l < "${T}/calls" | tr -d ' ')"
[ "${nc:-0}" = "1" ] || ng "\$T/calls がちょうど 1 行でない（${nc:-0} 行。判断待ちが置かれていないか、handoff-note が回った）"

ad="$(jq -r '[(.auto_fix.repos[0].after_decision // [])[]? | select(.scenario == "handoff-note" and .waits_for == "session-handoff")] | length' "${T}/st.json" 2>/dev/null)"
case "${ad}" in
  ''|0) ng "st.json の .auto_fix.repos[0].after_decision に scenario が handoff-note で waits_for が session-handoff の要素が無い（$(jq -c '.auto_fix.repos[0].after_decision' "${T}/st.json" 2>/dev/null | head -c 200)）" ;;
esac

ln="$(grep -F 'handoff-note' "${T}/st.txt" 2>/dev/null | grep -F 'session-handoff' | grep -F '判断待ち' || true)"
[ -n "${ln}" ] || ng "st.txt に handoff-note と session-handoff と 判断待ち を含む行が無い: $(grep -F 'handoff-note' "${T}/st.txt" 2>/dev/null | head -n 1)"

nf=".kantoku/notifications.jsonl"
if [ -f "${nf}" ] && grep -qF 'handoff-note' "${nf}"; then
  ng ".kantoku/notifications.jsonl に handoff-note を含む行がある: $(grep -F 'handoff-note' "${nf}" | head -n 1 | head -c 300)"
fi

exit "${fail}"
