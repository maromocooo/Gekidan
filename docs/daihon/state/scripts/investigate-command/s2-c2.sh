#!/usr/bin/env bash
# daihon-check: investigate-command/s2-c2
# def-hash: sha256:9a3b162ed150da9dee6b6719a5315061b39ebdb95fefec0f6c07ddc312e0a1fe
# 偽の調べ役が作業中のフォルダにファイルを作ったとき、kantoku investigate が答えを捨てて 0 でなく終わり、
# 全文が discarded で残り、作られたファイルは戻されずに残ることを確かめる。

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

FAKE_INV=write DAIHON_AGENT=caller-x KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku investigate session-handoff > "${T}/out.txt" 2>&1
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code}" != 0 ] || ng "kantoku investigate の終了コードが 0（調べ役がファイルを変えたのに 0 で終わった）"

for s in 'inv-wrote.txt' '捨て'; do
  grep -qF -- "${s}" "${T}/out.txt" || ng "out.txt に「${s}」が無い: $(head -n 3 "${T}/out.txt" | tr '\n' ' ')"
done
if grep -qF -- 'REQ-7a2' "${T}/out.txt"; then
  ng "out.txt に捨てたはずの答えの REQ-7a2 が出ている"
fi

dir="${T}/w/.kantoku/investigations"
f=""
if [ -d "${dir}" ]; then
  f=$(find "${dir}" -mindepth 1 -maxdepth 1 -type f -name '*.json' | sort | tail -n 1)
fi
if [ -z "${f}" ]; then
  ng ".kantoku/investigations/ に全文のファイルが無い"
else
  st=$(jq -r .status "${f}" 2>/dev/null)
  [ "${st}" = discarded ] || ng "全文のファイルの status が「${st}」（discarded でない）"
  ch=$(jq -c .changed "${f}" 2>/dev/null)
  case "${ch}" in
    *inv-wrote.txt*) : ;;
    *) ng "全文のファイルの changed に inv-wrote.txt が無い: ${ch}" ;;
  esac
fi

[ -e "${T}/w/inv-wrote.txt" ] || ng "調べ役が作った inv-wrote.txt が残っていない（戻されたか消された）"

exit "${fail}"
