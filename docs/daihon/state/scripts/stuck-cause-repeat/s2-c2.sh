#!/usr/bin/env bash
# daihon-check: stuck-cause-repeat/s2-c2
# def-hash: sha256:b9044dfef5da9cb7a94a3ac2c35e6c762a664d58e1e36a12d6d2f62d55859411
# kantoku investigate --counts が、status が ok の発見だけを原因ごと・細かい種類ごとに数え、調べ役を呼ばない
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN があるシェルでは準備 I の kantoku fix と kantoku investigate が呼べないので、このチェックはここでは確かめられない" >&2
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
trap 'cd / ; rm -rf "${T}"' EXIT
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

# 準備 I（investigate-command の s1-c1）
mkdir -p "${T}/s" "${T}/toolsrc" && printf 'fn check() {}\n' > "${T}/toolsrc/lint.rs"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w" || { echo "NG: Daihon/examples/v2 を写せない"; exit 1; }
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }

# commit の前に、4 つの発見を置く
F="${T}/w/daihon/state/findings"
mkdir -p "${F}"
printf '%s\n' '{"daihon":2,"id":"f-20261201-session-start-1","at":"2026-12-01T09:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"前の詰まり","kantoku_investigation":{"status":"ok","cause":"tool","kind":"lint-overmatch","file":".kantoku/investigations/x.json"}}' > "${F}/f-20261201-session-start-1.json"
printf '%s\n' '{"daihon":2,"id":"f-20261201-session-start-2","at":"2026-12-01T09:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"前の詰まり","kantoku_investigation":{"status":"ok","cause":"script","kind":"check-wording","file":".kantoku/investigations/x.json"}}' > "${F}/f-20261201-session-start-2.json"
printf '%s\n' '{"daihon":2,"id":"f-20261202-session-start-3","at":"2026-12-02T09:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"前の詰まり","kantoku_investigation":{"status":"ok","cause":"tool","kind":"lint-overmatch","file":".kantoku/investigations/x.json"}}' > "${F}/f-20261202-session-start-3.json"
printf '%s\n' '{"daihon":2,"id":"f-20261202-session-start-4","at":"2026-12-02T10:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"前の詰まり","kantoku_investigation":{"status":"timeout","cause":"tool","kind":"lint-overmatch","file":".kantoku/investigations/x.json"}}' > "${F}/f-20261202-session-start-4.json"

git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

# 偽の開発役（準備 I）
cat > "${T}/noop.sh" <<EOF
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
EOF
kantoku fix --scenario session-handoff --yes --max-retries 1 --worker "cmd:sh ${T}/noop.sh" > "${T}/fix.txt" 2>&1

TS="$(cd "${T}/toolsrc" && pwd -P)"
printf '{"tool_sources":["%s"],"timeout":"30s"}\n' "${TS}" > "${T}/s/investigate.json"

# 偽の調べ役（準備 I。このチェックでは渡さない）
cat > "${T}/inv.sh" <<EOF
T="${T}"
EOF
cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
echo "調べた"
printf '{"cause":"tool","kind":"lint-overmatch","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
EOF

kantoku investigate --counts > "${T}/c.txt"; code=$?
echo "exit=${code}"
kantoku investigate --counts --json > "${T}/c.json"

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code}" = "0" ] || ng "kantoku investigate --counts の終了コードが 0 でない（${code}）: $(head -n 3 "${T}/c.txt" | tr '\n' ' ')"

v="$(jq .causes.tool "${T}/c.json" 2>/dev/null)"
[ "${v}" = "2" ] || ng "jq .causes.tool が 2 でない（${v:-読めない}）"
v="$(jq .causes.script "${T}/c.json" 2>/dev/null)"
[ "${v}" = "1" ] || ng "jq .causes.script が 1 でない（${v:-読めない}）"
v="$(jq .causes.product "${T}/c.json" 2>/dev/null)"
[ "${v}" = "0" ] || ng "jq .causes.product が 0 でない（${v:-読めない}）"
v="$(jq .causes.environment "${T}/c.json" 2>/dev/null)"
[ "${v}" = "0" ] || ng "jq .causes.environment が 0 でない（${v:-読めない}）"

v="$(jq -r '.kinds[0].kind' "${T}/c.json" 2>/dev/null)"
[ "${v}" = "lint-overmatch" ] || ng "jq -r .kinds[0].kind が lint-overmatch でない（${v:-読めない}）"
v="$(jq '.kinds[0].count' "${T}/c.json" 2>/dev/null)"
[ "${v}" = "2" ] || ng "jq .kinds[0].count が 2 でない（${v:-読めない}）"
for id in f-20261201-session-start-1 f-20261202-session-start-3; do
  jq -e --arg id "${id}" '.kinds[0].findings | index($id) != null' "${T}/c.json" >/dev/null 2>&1 \
    || ng ".kinds[0].findings に ${id} が無い"
done
if grep -qF -- 'f-20261202-session-start-4' "${T}/c.json"; then
  ng "c.json に f-20261202-session-start-4 がある"
fi

grep -qF -- '道具の側' "${T}/c.txt" || ng "c.txt に「道具の側」が無い"
grep -qF -- 'lint-overmatch' "${T}/c.txt" || ng "c.txt に lint-overmatch が無い"

if [ -d "${T}/w/.kantoku/investigations" ]; then
  n="$(find "${T}/w/.kantoku/investigations" -name '*.json' -type f | wc -l | tr -d ' ')"
  [ "${n}" = "0" ] || ng ".kantoku/investigations/ に .json のファイルが ${n} 個ある"
fi

exit "${fail}"
