#!/usr/bin/env bash
# daihon-check: stuck-cause-repeat/s1-c2
# def-hash: sha256:978be577a69ecfed82a47646c5f5da67579e43057a3c59b2ecfa3ef27cae3ef9
# 前のカードが無いとき、詰まりの発見の .detail に「同じ種類」が無く、kantoku_investigation に repeat が無い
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

cat > "${T}/noop.sh" <<NOOP
#!/bin/sh
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
NOOP
# runs_per_day は 10 にする
printf '%s\n' '{"runs_per_day":10,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"
printf '%s\n' '{"timeout":"30s"}' > "${T}/s/investigate.json"

# 偽の調べ役（s1-c1 と同じ。ok の cause は tool、kind は " Lint-Overmatch "）
cat > "${T}/inv.sh" <<EOF
T="${T}"
EOF
cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
n=$(wc -l < "${T}/inv.calls" | tr -d ' ')
cat > "${T}/inv.prompt.${n}"
echo "調べた"
printf '{"cause":"tool","kind":" Lint-Overmatch ","diagnosis":"INV-DIAG-3e1 inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n'
EOF

# commit の前に何も足さない（前のカードに見立てた発見は置かない）
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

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
while [ "${i}" -lt 90 ]; do
  stopped="$(kantoku daemon status --json 2>/dev/null | jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .stopped][0] // empty' 2>/dev/null)"
  [ "${stopped}" = "true" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

# kind が stuck で scenario が session-handoff の発見（1 つ以上あること。あるものは全部確かめる）
nf=0
for x in daihon/state/findings/*.json; do
  [ -f "${x}" ] || continue
  [ "$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | "y"' "${x}" 2>/dev/null)" = "y" ] || continue
  nf=$((nf + 1))
  jq -r '.detail // empty' "${x}" > "${T}/detail.txt"
  if grep -qF -- '同じ種類' "${T}/detail.txt"; then
    ng "発見（${x}）の .detail に「同じ種類」がある"
  fi
  h="$(jq -r 'if (.kantoku_investigation | type) == "object" then (.kantoku_investigation | has("repeat")) else false end' "${x}" 2>/dev/null)"
  if [ "${h}" != "false" ]; then
    ng "発見（${x}）の .kantoku_investigation に repeat がある（$(jq -c '.kantoku_investigation.repeat' "${x}" 2>/dev/null)）"
  fi
done
if [ "${nf}" = "0" ]; then
  ng "kind が stuck で scenario が session-handoff の発見が無い（session-handoff の stopped: ${stopped:-なし}）"
fi

exit "${fail}"
