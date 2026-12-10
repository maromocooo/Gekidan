#!/usr/bin/env bash
# daihon-check: investigate-command/s3-c2
# def-hash: sha256:112b38cd19490d6b089043e5edf55979f6a9647d161ec08dcd9f620bdd07c282
# 中から呼ばれた印があるとき・調べ役が none のとき・材料が無いシナリオのときは、調べ役を呼ばずに 0 でなく終わり、全文も残さないことを確かめる。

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
T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "NG: kantoku の実行ファイルが .tools/bin に無い"
  exit 1
fi

# 準備 I
mkdir -p "${T}/s" "${T}/toolsrc" && printf 'fn check() {}\n' > "${T}/toolsrc/lint.rs"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w" || { echo "NG: Daihon/examples/v2 を写せない"; exit 1; }
cd "${T}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base

# 偽の開発役
cat > "${T}/noop.sh" <<EOF
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
EOF
kantoku fix --scenario session-handoff --yes --max-retries 1 --worker "cmd:sh ${T}/noop.sh" > "${T}/fix.txt" 2>&1

TS="$(cd "${T}/toolsrc" && pwd -P)"
printf '{"tool_sources":["%s"],"timeout":"30s"}\n' "${TS}" > "${T}/s/investigate.json"

# 偽の調べ役
cat > "${T}/inv.sh" <<EOF
T="${T}"
EOF
cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
n=$(wc -l < "${T}/inv.calls" | tr -d ' ')
cat > "${T}/inv.prompt.${n}"
echo "mark=${DAIHON_AGENT-} inside=${GEKIDAN_INSIDE_RUN-}" >> "${T}/inv.env"
emit() {
  if [ "${1}" = noreq ]; then
    printf '{"cause":"tool","kind":"lint-overmatch","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
  else
    printf '{"cause":"tool","kind":"lint-overmatch","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
  fi
}
case "${FAKE_INV:-ok}" in
  ok) echo "調べた"; emit ok ;;
  noreq) echo "調べた"; emit noreq ;;
  write) : > inv-wrote.txt; echo "調べた"; emit ok ;;
  slow) echo $$ > "${T}/inv.pid"; sleep 60 ;;
esac
EOF

GEKIDAN_INSIDE_RUN=kantoku-fix KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku investigate session-handoff > "${T}/outA.txt" 2>&1
codeA=$?
echo "exitA=${codeA}"
KANTOKU_INVESTIGATOR=none kantoku investigate session-handoff > "${T}/outB.txt" 2>&1
codeB=$?
echo "exitB=${codeB}"
KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku investigate session-start > "${T}/outC.txt" 2>&1
codeC=$?
echo "exitC=${codeC}"

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${codeA}" != 0 ] || ng "GEKIDAN_INSIDE_RUN を付けた kantoku investigate の終了コードが 0"
[ "${codeB}" != 0 ] || ng "KANTOKU_INVESTIGATOR=none の kantoku investigate の終了コードが 0"
[ "${codeC}" != 0 ] || ng "材料の無い session-start の kantoku investigate の終了コードが 0"
grep -qF -- 'GEKIDAN_INSIDE_RUN' "${T}/outA.txt" || ng "outA.txt に GEKIDAN_INSIDE_RUN が無い: $(head -n 3 "${T}/outA.txt" | tr '\n' ' ')"
grep -qF -- '材料' "${T}/outC.txt" || ng "outC.txt に「材料」が無い: $(head -n 3 "${T}/outC.txt" | tr '\n' ' ')"
[ ! -e "${T}/inv.calls" ] || ng "inv.calls がある（調べ役が $(wc -l < "${T}/inv.calls" | tr -d ' ') 回呼ばれた）"

dir="${T}/w/.kantoku/investigations"
cnt=0
if [ -d "${dir}" ]; then
  cnt=$(find "${dir}" -mindepth 1 -maxdepth 1 -type f -name '*.json' | wc -l | tr -d ' ')
fi
[ "${cnt}" = 0 ] || ng ".kantoku/investigations/ に .json のファイルが ${cnt} 個ある"

exit "${fail}"
