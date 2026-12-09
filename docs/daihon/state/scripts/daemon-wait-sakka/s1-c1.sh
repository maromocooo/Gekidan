#!/usr/bin/env bash
# daihon-check: daemon-wait-sakka/s1-c1
# def-hash: sha256:88c9f817d0d126feb002c46e3db0059afc4f99c7dcf81c91698aa4a9d698fdc2
# 準備 B のあと、生きているプロセスの番号を入れた .kantoku/sakka-writing.json があるあいだ、
# デーモンが修正ループを始めずに sakka_writing で待ち、プロセスが止まると続けるか確かめる。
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

P=""
cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  if [ -n "${P}" ]; then
    kill "${P}" 2>/dev/null || true
    wait "${P}" 2>/dev/null || true
  fi
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

# 準備 B
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-09T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

cat > "${T}/noop.sh" <<NOOP
#!/bin/sh
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
NOOP
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

# 動いているプロセスと、その番号を入れた Sakka の印
sleep 60 >/dev/null 2>&1 &
P=$!
mkdir -p .kantoku
MARK="{\"pid\":${P},\"command\":\"brief\",\"started_at\":\"2026-12-09T10:00:00+09:00\"}"
printf '%s\n' "${MARK}" > .kantoku/sakka-writing.json
cp .kantoku/sakka-writing.json "${T}/mark.orig"

if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
while [ "${i}" -lt 15 ]; do
  s="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].state // empty' 2>/dev/null)"
  [ "${s}" = "waiting" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st1.json" 2>"${T}/st1.err"
kantoku daemon status > "${T}/st1.txt" 2>&1

calls_before=no
[ -e "${T}/calls" ] && calls_before=yes

kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

i=0
while [ "${i}" -lt 20 ]; do
  [ -e "${T}/calls" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $1"; fail=1; }

if ! jq -e . "${T}/st1.json" >/dev/null 2>&1; then
  ng "st1.json が JSON として読めない: $(head -c 300 "${T}/st1.json") / $(tail -n 3 "${T}/st1.err" | tr '\n' ' ')"
else
  reason="$(jq -r '.auto_fix.repos[0].reason // empty' "${T}/st1.json")"
  [ "${reason}" = "sakka_writing" ] || ng ".auto_fix.repos[0].reason が sakka_writing でない（$(jq -c '.auto_fix.repos[0] | {state, reason}' "${T}/st1.json" 2>/dev/null)）"
  rt="$(jq -r '.auto_fix.runs_today // empty' "${T}/st1.json")"
  [ "${rt}" = "0" ] || ng ".auto_fix.runs_today が 0 でない（${rt:-無い}）"
fi

grep -q 'Sakka が台本を書き終えるのを待っている' "${T}/st1.txt" || ng "st1.txt に「Sakka が台本を書き終えるのを待っている」が無い（$(head -c 400 "${T}/st1.txt" | tr '\n' ' ')）"

[ "${calls_before}" = "no" ] || ng "Sakka の印のプロセスを止める前に \$T/calls ができている（開発役が呼ばれた）"
[ -e "${T}/calls" ] || ng "Sakka の印のプロセスを止めたあと、20 秒待っても \$T/calls ができない"

N="${T}/w/.kantoku/notifications.jsonl"
if [ -f "${N}" ] && grep -q 'sakka_writing' "${N}"; then
  ng ".kantoku/notifications.jsonl に sakka_writing を含む行がある（$(grep 'sakka_writing' "${N}" | head -n 1 | head -c 300)）"
fi

if [ ! -f "${T}/w/.kantoku/sakka-writing.json" ]; then
  ng "最後に .kantoku/sakka-writing.json が無い"
elif ! cmp -s "${T}/mark.orig" "${T}/w/.kantoku/sakka-writing.json"; then
  ng ".kantoku/sakka-writing.json の中身が書いたときと違う（$(head -c 300 "${T}/w/.kantoku/sakka-writing.json")）"
fi

exit "${fail}"
