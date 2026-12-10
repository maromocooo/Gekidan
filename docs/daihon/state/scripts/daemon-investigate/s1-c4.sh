#!/usr/bin/env bash
# daihon-check: daemon-investigate/s1-c4
# def-hash: sha256:f5a9571724fccabdc6c689194a44f842e4c36525eb04e1ea0025ff8fe87af002
# 発見に入れる kind は、空白を除いて小文字にした形だけ。形が合わなければ kind のキーを入れず、元の文も発見に残さない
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

export KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"
# SAMPLE_CLI_FULL は付けない（試験台は "1" のときだけ全部ある状態になる）
export SAMPLE_CLI_FULL=0

T1=""
T2=""
cleanup() {
  for t in "${T1}" "${T2}"; do
    [ -n "${t}" ] || continue
    KANTOKU_STATE_DIR="${t}/s" KANTOKU_DB_PATH="${t}/k.db" kantoku daemon stop >/dev/null 2>&1 || true
  done
  cd / || true
  [ -n "${T1}" ] && rm -rf "${T1}"
  [ -n "${T2}" ] && rm -rf "${T2}"
}
trap cleanup EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# s1-c2 と同じ準備をして、デーモンを session-handoff が止まるまで回す。
# 引数: 一時フォルダ、偽の調べ役が ok の JSON に書く kind
run_case() {
  local T="$1" kind="$2"
  export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db"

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
  printf '%s\n' '{"runs_per_day":10,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"
  printf '%s\n' '{"timeout":"30s"}' > "${T}/s/investigate.json"

  # 偽の調べ役（investigate-command の s1-c1 と同じ。ok の cause は product、kind は引数の値）
  cat > "${T}/inv.sh" <<EOF
T="${T}"
KIND='${kind}'
EOF
  cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
n=$(wc -l < "${T}/inv.calls" | tr -d ' ')
cat > "${T}/inv.prompt.${n}"
echo "調べた"
printf '{"cause":"product","kind":"%s","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${KIND}" "${HOME}"
EOF

  if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
    echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
    exit 1
  fi
  if ! KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
    echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
    exit 1
  fi

  local stopped="" i=0
  while [ "${i}" -lt 90 ]; do
    stopped="$(kantoku daemon status --json 2>/dev/null | jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .stopped][0] // empty' 2>/dev/null)"
    [ "${stopped}" = "true" ] && break
    sleep 1
    i=$((i + 1))
  done
  kantoku daemon stop >/dev/null 2>&1
  [ "${stopped}" = "true" ] || ng "（kind=「${kind}」の回）90 秒待っても session-handoff の stopped が true にならない（${stopped:-なし}）"
}

# kind が stuck で scenario が session-handoff の発見のファイルを並べる
stuck_findings() {
  local x
  for x in "$1"/w/daihon/state/findings/*.json; do
    [ -f "${x}" ] || continue
    if [ "$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | "y"' "${x}" 2>/dev/null)" = "y" ]; then
      printf '%s\n' "${x}"
    fi
  done
}

# 1 つめ: kind は「 Test-Bed-Default 」
T1="$(mktemp -d)"
run_case "${T1}" ' Test-Bed-Default '
cd / || true
n=0
while IFS= read -r ff; do
  [ -n "${ff}" ] || continue
  n=$((n + 1))
  v="$(jq -r '.kantoku_investigation.kind // empty' "${ff}")"
  [ "${v}" = "test-bed-default" ] || ng "1 つめの発見の .kantoku_investigation.kind が test-bed-default でない（${v:-なし}）"
done <<LIST
$(stuck_findings "${T1}")
LIST
[ "${n}" -ge 1 ] || ng "1 つめの回に、kind が stuck で scenario が session-handoff の発見が無い"

# 2 つめ: kind は「see INV-KIND-77 now」
T2="$(mktemp -d)"
run_case "${T2}" 'see INV-KIND-77 now'
cd / || true
n=0
while IFS= read -r ff; do
  [ -n "${ff}" ] || continue
  n=$((n + 1))
  v="$(jq -r '.kantoku_investigation.cause // empty' "${ff}")"
  [ "${v}" = "product" ] || ng "2 つめの発見の .kantoku_investigation.cause が product でない（${v:-なし}）"
  hk="$(jq -r 'if (.kantoku_investigation | type) == "object" then (.kantoku_investigation | has("kind")) else "noobj" end' "${ff}")"
  case "${hk}" in
    false) : ;;
    true) ng "2 つめの発見の .kantoku_investigation に kind のキーがある（$(jq -c '.kantoku_investigation.kind' "${ff}")）" ;;
    *) ng "2 つめの発見に .kantoku_investigation のオブジェクトが無い" ;;
  esac
  jq -r '.detail // empty' "${ff}" > "${T2}/detail.txt"
  for s in '調べ役:' '形が合わない'; do
    grep -qF -- "${s}" "${T2}/detail.txt" || ng "2 つめの発見の .detail に「${s}」が無い"
  done
  if grep -qF -- 'INV-KIND-77' "${ff}"; then
    ng "2 つめの発見のファイルの全文に「INV-KIND-77」がある"
  fi
done <<LIST
$(stuck_findings "${T2}")
LIST
[ "${n}" -ge 1 ] || ng "2 つめの回に、kind が stuck で scenario が session-handoff の発見が無い"

exit "${fail}"
