#!/usr/bin/env bash
# daihon-check: investigate-command/s1-c2
# def-hash: sha256:3026560003546b3397832583ced519e12beb0d3adcf6a98007e0289bc4fd3026
# kantoku investigate --json を偽の調べ役で呼び、決まった型の答えが伏せ字つきの JSON で出て、全文の場所が示されることを確かめる。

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

DAIHON_AGENT=caller-x KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku investigate session-handoff --json > "${T}/out.json" 2> "${T}/err.txt"
code=$?

fail=0
ng() { echo "NG: $*"; fail=1; }

if ! jq -e . "${T}/out.json" >/dev/null 2>&1; then
  echo "NG: out.json が JSON として読めない（終了コード ${code}）: $(head -n 3 "${T}/err.txt" | tr '\n' ' ')"
  exit 1
fi

v=$(jq -r .status "${T}/out.json")
[ "${v}" = ok ] || ng "status が「${v}」（ok でない）"
v=$(jq -r .cause "${T}/out.json")
[ "${v}" = tool ] || ng "cause が「${v}」（tool でない）"
v=$(jq -r .kind "${T}/out.json")
[ "${v}" = lint-overmatch ] || ng "kind が「${v}」（lint-overmatch でない）"
v=$(jq -r .request "${T}/out.json")
[ "${v}" = REQ-7a2 ] || ng "request が「${v}」（REQ-7a2 でない）"
v=$(jq -r .overreach "${T}/out.json")
[ "${v}" = OVR-5c ] || ng "overreach が「${v}」（OVR-5c でない）"
jq -r .diagnosis "${T}/out.json" | grep -qF -- '~/inv-x-9' || ng "diagnosis に ~/inv-x-9 が無い"

rel=$(jq -r .file "${T}/out.json")
case "${rel}" in
  .kantoku/investigations/*)
    [ -f "${T}/w/${rel}" ] || ng "file に出た ${rel} のファイルが作業フォルダの下に無い" ;;
  *)
    ng "file が「${rel}」（.kantoku/investigations/ で始まらない）" ;;
esac

if grep -qF -- "${HOME}/inv-x-9" "${T}/out.json"; then
  ng "out.json に伏せ字にしていないホームの場所の inv-x-9 がある"
fi

exit "${fail}"
