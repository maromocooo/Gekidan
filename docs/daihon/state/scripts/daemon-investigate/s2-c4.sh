#!/usr/bin/env bash
# daihon-check: daemon-investigate/s2-c4
# def-hash: sha256:cd850ed1b708db9e1d57f9795dac8df10cfa3a96a1806aeac79613ec1ca37157
# 1 回めで 1 日の上限を使い切ると、3 回めで止めたときの調べは limit になり、発見に「調べ役: 結果なし（1 日の上限）」が入る
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN があるシェルでは調べ役が呼べないので、このチェックはここでは確かめられない" >&2
  exit 77
fi
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT があると kantoku auto-fix の書き換えが受け付けられないので、この環境では確かめられない" >&2
  exit 77
fi
for c in jq git mktemp; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が無いので確かめられない" >&2
    exit 77
  fi
done

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない" >&2
  exit 77
fi

T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"
# SAMPLE_CLI_FULL は付けない（試験台は "1" のときだけ全部ある状態になる）
export SAMPLE_CLI_FULL=0

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

# 準備 A（daemon-auto-fix の s1-c1）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

cat > "${T}/noop.sh" <<NOOP
#!/bin/sh
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
NOOP
# runs_per_day は 10 にする
# s1-c2 の設定に same_reason_stop: false を足す
printf '%s\n' '{"runs_per_day":10,"run_time":"40s","poll":"1s","same_reason_stop":false}' > "${T}/s/auto-fix.json"
# s1-c2 の設定に per_day: 1 を足す
printf '%s\n' '{"timeout":"30s","per_day":1}' > "${T}/s/investigate.json"

# 偽の調べ役（investigate-command の s1-c1 と同じ。ok の cause は product、kind は test-bed-default）
cat > "${T}/inv.sh" <<EOF
T="${T}"
EOF
cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
n=$(wc -l < "${T}/inv.calls" | tr -d ' ')
cat > "${T}/inv.prompt.${n}"
echo "調べた"
printf '{"cause":"product","kind":"test-bed-default","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
EOF

if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

stopped=""
i=0
while [ "${i}" -lt 120 ]; do
  stopped="$(kantoku daemon status --json 2>/dev/null | jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .stopped][0] // empty' 2>/dev/null)"
  [ "${stopped}" = "true" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${stopped}" = "true" ] || ng "120 秒待っても session-handoff の stopped が true にならない（${stopped:-なし}）"

# 調べ役の呼び出しはちょうど 1 回（1 回めで 1 日の上限を使い切る）
calls=0
[ -f "${T}/inv.calls" ] && calls="$(wc -l < "${T}/inv.calls" | tr -d ' ')"
[ "${calls}" = "1" ] || ng "inv.calls が ${calls} 行（ちょうど 1 行でない）"

# 発見はちょうど 1 つ
ff=""
nf=0
for x in daihon/state/findings/*.json; do
  [ -f "${x}" ] || continue
  if [ "$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | "y"' "${x}" 2>/dev/null)" = "y" ]; then
    nf=$((nf + 1))
    ff="${x}"
  fi
done
if [ "${nf}" != "1" ]; then
  echo "NG: kind が stuck で scenario が session-handoff の発見がちょうど 1 つでない（${nf} 個）"
  exit 1
fi

v="$(jq -r '.kantoku_investigation.status // empty' "${ff}")"
[ "${v}" = "limit" ] || ng ".kantoku_investigation.status が limit でない（${v:-なし}）"

jq -r '.detail // empty' "${ff}" > "${T}/detail.txt"
for s in '調べ役: 結果なし' '1 日の上限'; do
  grep -qF -- "${s}" "${T}/detail.txt" || ng "発見の .detail に「${s}」が無い"
done

exit "${fail}"
