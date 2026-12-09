#!/usr/bin/env bash
# daihon-check: daemon-wait-sakka/s2-c1
# def-hash: sha256:77d5da5ab5a0098a2984cbda96ef26c14491e2bd8785e01384a18adf8d31fa86
# 準備 B と、生きているプロセスの番号を入れた .kantoku/sakka-writing.json を作り、
# デーモンを起こさずに手で kantoku fix を打つ。断らずに回し（75 でない・開発役が呼ばれる）、
# 標準エラーに Sakka が書いている最中だという注意（brief・10:00 を含む）がちょうど 1 行出るか確かめる。
set -u

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない"
  exit 77
fi

T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"
P=""

cleanup() {
  if [ -n "${P}" ]; then
    kill "${P}" 2>/dev/null || true
    wait "${P}" 2>/dev/null || true
  fi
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

# 生きているプロセスと Sakka の印
sleep 60 &
P=$!
mkdir -p .kantoku
printf '%s\n' "{\"pid\":${P},\"command\":\"brief\",\"started_at\":\"2026-12-09T10:00:00+09:00\"}" > .kantoku/sakka-writing.json

kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh ${T}/noop.sh" > "${T}/out.txt" 2> "${T}/err.txt"
code=$?
echo "exit=${code}"

kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -ne 75 ] || ng "kantoku fix が 75 で終わった（手で打つ修正ループが断られた）: $(tail -n 3 "${T}/err.txt" | tr '\n' ' ')"
[ -e "${T}/calls" ] || ng "\$T/calls が無い（開発役が呼ばれていない）: $(tail -n 3 "${T}/err.txt" | tr '\n' ' ')"

n="$(grep -F 'Sakka' "${T}/err.txt" | grep -F '書いている' | grep -F 'brief' | grep -cF '10:00')"
[ "${n}" = 1 ] || ng "err.txt に Sakka・書いている・brief・10:00 をどれも含む行が ${n} 行（ちょうど 1 行でない）: $(grep -F 'Sakka' "${T}/err.txt" | head -n 3 | tr '\n' ' ')"

exit "${fail}"
