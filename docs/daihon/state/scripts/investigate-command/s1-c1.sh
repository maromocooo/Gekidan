#!/usr/bin/env bash
# daihon-check: investigate-command/s1-c1
# def-hash: sha256:40c60686c7bcf2e2a480c70d2bd39ae34defd690013325d809ee4ec94763e246
# kantoku investigate を偽の調べ役で呼び、決まった型の答えが伏せ字つきで出て、全文が残ることを確かめる。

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

DAIHON_AGENT=caller-x KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku investigate session-handoff > "${T}/out.txt" 2>&1
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code}" = 0 ] || ng "kantoku investigate の終了コードが ${code}（0 でない）: $(head -n 3 "${T}/out.txt" | tr '\n' ' ')"

calls=0
[ -f "${T}/inv.calls" ] && calls=$(wc -l < "${T}/inv.calls" | tr -d ' ')
[ "${calls}" = 1 ] || ng "inv.calls が ${calls} 行（ちょうど 1 行でない）"

for s in '道具の側' 'lint-overmatch' 'INV-DIAG-3e1' 'EVI-1' 'HOW-1' 'FIX-1' 'REQ-7a2' 'CHK-1' 'OUT-1' '要件に無い変更' 'OVR-5c' '従わなかった指示' 'REF-9d' '~/inv-x-9'; do
  grep -qF -- "${s}" "${T}/out.txt" || ng "out.txt に「${s}」が無い"
done
for s in '断られた操作' 'claude_args' "${HOME}/inv-x-9"; do
  if grep -qF -- "${s}" "${T}/out.txt"; then ng "out.txt に「${s}」がある"; fi
done

rel=$(grep -oE '\.kantoku/investigations/[^[:space:]`"'"'"']*\.json' "${T}/out.txt" | head -n 1)
if [ -z "${rel}" ]; then
  ng "out.txt に .kantoku/investigations/ で始まり .json で終わる場所が無い"
elif [ ! -f "${T}/w/${rel}" ]; then
  ng "out.txt に出た全文の場所 ${rel} のファイルが無い"
else
  f="${T}/w/${rel}"
  st=$(jq -r .status "${f}" 2>/dev/null)
  [ "${st}" = ok ] || ng "全文のファイルの status が「${st}」（ok でない）"
  ca=$(jq -r .result.cause "${f}" 2>/dev/null)
  [ "${ca}" = tool ] || ng "全文のファイルの result.cause が「${ca}」（tool でない）"
  jq -r .output "${f}" 2>/dev/null | grep -qF -- "${HOME}/inv-x-9" || ng "全文のファイルの output に伏せ字にしないホームの場所の inv-x-9 が無い"
fi

if [ ! -f "${T}/inv.env" ] || ! grep -qxF 'mark=kantoku-investigator inside=kantoku-investigate' "${T}/inv.env"; then
  ng "inv.env が「mark=kantoku-investigator inside=kantoku-investigate」でない: $(cat "${T}/inv.env" 2>/dev/null | tr '\n' ' ')"
fi

p="${T}/inv.prompt.1"
if [ ! -f "${p}" ]; then
  ng "inv.prompt.1 が無い（頼みの文を受け取っていない）"
else
  grep -qE '\.kantoku/tasks/[^[:space:]]*session-handoff' "${p}" || ng "頼みの文に .kantoku/tasks/ で始まり session-handoff を含む場所が無い"
  for s in 'daihon/scenarios/session-handoff.md' "${TS}" '読むだけ' '在るか無いか' '道具の側' '台本の側' '製品の側' '環境' 'cause' 'request' 'check_proposal'; do
    grep -qF -- "${s}" "${p}" || ng "頼みの文に「${s}」が無い"
  done
fi

exit "${fail}"
