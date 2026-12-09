#!/usr/bin/env bash
# daihon-check: daemon-wait-sakka/s1-c2
# def-hash: sha256:e0b5b4d8715c6dfa73d47c33075b5454e466687d6a1091b1f24336e6199b1d13
# 準備 B のあと、もう終わったプロセスの番号を入れた .kantoku/sakka-writing.json（古い印）では、
# デーモンが待たずに修正ループを回し（開発役が呼ばれ）、印を消さず書き換えないか確かめる。
set -u

ROOT="$(pwd)"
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

# もう終わったプロセスの番号を入れた Sakka の印（古い印）
sh -c 'exit 0' &
Q=$!
wait "${Q}"
mkdir -p .kantoku
MARK="{\"pid\":${Q},\"command\":\"brief\",\"started_at\":\"2026-12-09T10:00:00+09:00\"}"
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
while [ "${i}" -lt 20 ]; do
  [ -e "${T}/calls" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $1"; fail=1; }

[ -e "${T}/calls" ] || ng "古い印（終わったプロセスの番号）なのに、20 秒待っても \$T/calls ができない（開発役が呼ばれない）"

if [ ! -f "${T}/w/.kantoku/sakka-writing.json" ]; then
  ng "最後に .kantoku/sakka-writing.json が無い"
elif ! cmp -s "${T}/mark.orig" "${T}/w/.kantoku/sakka-writing.json"; then
  ng ".kantoku/sakka-writing.json の中身が書いたときと違う（$(head -c 300 "${T}/w/.kantoku/sakka-writing.json")）"
fi

exit "${fail}"
