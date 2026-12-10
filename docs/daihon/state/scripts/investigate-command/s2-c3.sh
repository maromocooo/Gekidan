#!/usr/bin/env bash
# daihon-check: investigate-command/s2-c3
# def-hash: sha256:943e94cb8efcee194d6c3bde7d82de035db6825fe9bf159b4764d4aa1b40a657
# 偽の調べ役が時間の上限（3s）を過ぎても終わらないとき、kantoku investigate が調べ役を止めて「時間の上限」で
# 0 でなく終わり、全文が timeout で残り、調べ役のプロセスが残っていないことを確かめる。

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
cleanup() {
  if [ -s "${T}/inv.pid" ]; then
    p=$(cat "${T}/inv.pid")
    pkill -P "${p}" 2>/dev/null
    kill "${p}" 2>/dev/null
  fi
  rm -rf "${T}"
}
trap cleanup EXIT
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
printf '{"tool_sources":["%s"],"timeout":"3s"}\n' "${TS}" > "${T}/s/investigate.json"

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

S=$(date +%s)
FAKE_INV=slow DAIHON_AGENT=caller-x KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku investigate session-handoff > "${T}/out.txt" 2>&1
code=$?
E=$(date +%s)
echo "exit=${code}"
sleep 1
pid=""
[ -s "${T}/inv.pid" ] && pid=$(cat "${T}/inv.pid")
alive=1
if [ -n "${pid}" ]; then
  kill -0 "${pid}" 2>/dev/null
  alive=$?
fi
echo "alive=${alive}"

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code}" != 0 ] || ng "kantoku investigate の終了コードが 0（時間の上限を過ぎたのに 0 で終わった）"
el=$((E - S))
[ "${el}" -le 20 ] || ng "kantoku investigate に ${el} 秒かかった（20 秒を超えた）"
[ -n "${pid}" ] || ng "偽の調べ役が呼ばれていない（inv.pid が無い）: $(head -n 3 "${T}/out.txt" | tr '\n' ' ')"
grep -qF -- '時間の上限' "${T}/out.txt" || ng "out.txt に「時間の上限」が無い: $(head -n 3 "${T}/out.txt" | tr '\n' ' ')"

dir="${T}/w/.kantoku/investigations"
f=""
if [ -d "${dir}" ]; then
  f=$(find "${dir}" -mindepth 1 -maxdepth 1 -type f -name '*.json' | sort | tail -n 1)
fi
if [ -z "${f}" ]; then
  ng ".kantoku/investigations/ に全文のファイルが無い"
else
  st=$(jq -r .status "${f}" 2>/dev/null)
  [ "${st}" = timeout ] || ng "全文のファイルの status が「${st}」（timeout でない）"
fi

[ "${alive}" != 0 ] || ng "時間の上限のあとも調べ役（pid ${pid}）が残っている"

exit "${fail}"
