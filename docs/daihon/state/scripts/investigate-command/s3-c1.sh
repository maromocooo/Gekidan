#!/usr/bin/env bash
# daihon-check: investigate-command/s3-c1
# def-hash: sha256:34e555a23a9d31e1d164f812d69e78e999ea247b4ae9640d02d00064b5195b59
# investigate.json に per_day=2 を足して kantoku investigate を 3 回続けると、3 回めだけ「1 日の上限」で呼ばずに 0 でなく終わることを確かめる。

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
printf '{"tool_sources":["%s"],"timeout":"30s","per_day":2}\n' "${TS}" > "${T}/s/investigate.json"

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

for n in 1 2 3; do
  DAIHON_AGENT=caller-x KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku investigate session-handoff > "${T}/out${n}.txt" 2>&1
  c=$?
  echo "exit${n}=${c}"
  eval "code${n}=${c}"
done

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code1}" = 0 ] || ng "1 回めの kantoku investigate の終了コードが ${code1}（0 でない）: $(head -n 3 "${T}/out1.txt" | tr '\n' ' ')"
[ "${code2}" = 0 ] || ng "2 回めの kantoku investigate の終了コードが ${code2}（0 でない）: $(head -n 3 "${T}/out2.txt" | tr '\n' ' ')"
[ "${code3}" != 0 ] || ng "3 回めの kantoku investigate の終了コードが 0（1 日の上限を超えたのに 0 で終わった）"
grep -qF -- '1 日の上限' "${T}/out3.txt" || ng "out3.txt に「1 日の上限」が無い: $(head -n 3 "${T}/out3.txt" | tr '\n' ' ')"

calls=0
[ -f "${T}/inv.calls" ] && calls=$(wc -l < "${T}/inv.calls" | tr -d ' ')
[ "${calls}" = 2 ] || ng "inv.calls が ${calls} 行（ちょうど 2 行でない）"

dir="${T}/w/.kantoku/investigations"
cnt=0
if [ -d "${dir}" ]; then
  cnt=$(find "${dir}" -mindepth 1 -maxdepth 1 -type f | wc -l | tr -d ' ')
fi
[ "${cnt}" = 2 ] || ng ".kantoku/investigations/ のファイルが ${cnt} 個（ちょうど 2 つでない）"

exit "${fail}"
