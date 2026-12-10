#!/usr/bin/env bash
# daihon-check: stuck-cause-repeat/s2-c1
# def-hash: sha256:1e1a019b0a16bf8d8c48f097ea67bfe79197d050fb2cc06a581aed5307e09093
# kantoku investigate を手で呼んだとき、同じ細かい種類の前のカードがあれば「これまでのカードで同じ種類: 1 件」と前の id が出て、--json の repeat が 2 になる
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN があるシェルでは kantoku investigate は呼べないので、このチェックはここでは確かめられない" >&2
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

# commit の前に、前の詰まりのカードに見立てた 2 つの発見を置く（s1-c1 と同じ）
mkdir -p "${T}/w/daihon/state/findings"
printf '%s\n' '{"daihon":2,"id":"f-20261201-session-start-1","at":"2026-12-01T09:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"前の詰まり","kantoku_investigation":{"status":"ok","cause":"tool","kind":"lint-overmatch","file":".kantoku/investigations/x.json"}}' > "${T}/w/daihon/state/findings/f-20261201-session-start-1.json"
printf '%s\n' '{"daihon":2,"id":"f-20261201-session-start-2","at":"2026-12-01T09:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"前の詰まり","kantoku_investigation":{"status":"ok","cause":"script","kind":"check-wording","file":".kantoku/investigations/x.json"}}' > "${T}/w/daihon/state/findings/f-20261201-session-start-2.json"

git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

# 偽の開発役
cat > "${T}/noop.sh" <<EOF
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
EOF
kantoku fix --scenario session-handoff --yes --max-retries 1 --worker "cmd:sh ${T}/noop.sh" > "${T}/fix.txt" 2>&1

TS="$(cd "${T}/toolsrc" && pwd -P)"
printf '{"tool_sources":["%s"],"timeout":"30s"}\n' "${TS}" > "${T}/s/investigate.json"

# 偽の調べ役（kind は lint-overmatch）
cat > "${T}/inv.sh" <<EOF
T="${T}"
EOF
cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
n=$(wc -l < "${T}/inv.calls" | tr -d ' ')
cat > "${T}/inv.prompt.${n}"
echo "mark=${DAIHON_AGENT-} inside=${GEKIDAN_INSIDE_RUN-}" >> "${T}/inv.env"
echo "調べた"
printf '{"cause":"tool","kind":"lint-overmatch","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
EOF

KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku investigate session-handoff > "${T}/out.txt" 2>&1
code1=$?
KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku investigate session-handoff --json > "${T}/out.json"
code2=$?

fail=0
ng() { echo "NG: $*"; fail=1; }

grep -qF -- 'これまでのカードで同じ種類: 1 件' "${T}/out.txt" || ng "out.txt に「これまでのカードで同じ種類: 1 件」が無い（終了コード ${code1}）: $(head -n 3 "${T}/out.txt" | tr '\n' ' ')"
grep -qF -- 'f-20261201-session-start-1' "${T}/out.txt" || ng "out.txt に「f-20261201-session-start-1」が無い"

r="$(jq .repeat "${T}/out.json" 2>/dev/null)"
[ "${r}" = "2" ] || ng "jq .repeat が 2 でない（${r:-読めない}、終了コード ${code2}）"

exit "${fail}"
