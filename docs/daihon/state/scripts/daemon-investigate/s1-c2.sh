#!/usr/bin/env bash
# daihon-check: daemon-investigate/s1-c2
# def-hash: sha256:1c947d6fd6e8a2321b6ae9c6dd76d171f18b13aefd7dffa7bdae9f638773711b
# 同じ理由で 2 回めに止めたとき、調べ役は呼び直さず、1 回めの調べの仕分けと全文の場所だけが詰まりの発見に付く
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
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

cat > "${T}/noop.sh" <<NOOP
#!/bin/sh
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
NOOP
# runs_per_day は 10 にする
printf '%s\n' '{"runs_per_day":10,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"
printf '%s\n' '{"timeout":"30s"}' > "${T}/s/investigate.json"

# 偽の調べ役（investigate-command の s1-c1 と同じ。ok の cause は product、kind は test-bed-default）
cat > "${T}/inv.sh" <<EOF
T="${T}"
EOF
cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
n=$(wc -l < "${T}/inv.calls" | tr -d ' ')
cat > "${T}/inv.prompt.${n}"
echo "調べた"
printf '{"cause":"product","kind":"test-bed-default","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
EOF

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
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${stopped}" = "true" ] || ng "90 秒待っても session-handoff の stopped が true にならない（${stopped:-なし}）"

# st.json の failures
f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0] | .failures // empty' "${T}/st.json" 2>/dev/null)"
[ "${f}" = "2" ] || ng "st.json で session-handoff の failures が 2 でない（${f:-なし}）"

# 調べ役の呼び出しはちょうど 1 回
calls=0
[ -f "${T}/inv.calls" ] && calls="$(wc -l < "${T}/inv.calls" | tr -d ' ')"
[ "${calls}" = "1" ] || ng "inv.calls が ${calls} 行（ちょうど 1 行でない）"

# 1 つめの merge_blocked の行の data.investigation.file
mbfile=""
if [ -f .kantoku/notifications.jsonl ]; then
  mbfile="$(jq -R -r 'fromjson? | select(.data.reason? == "merge_blocked") | (.data.investigation.file // "")' .kantoku/notifications.jsonl 2>/dev/null | head -n 1)"
fi
[ -n "${mbfile}" ] || ng "1 つめの merge_blocked の行に data.investigation.file が無い"

# 発見はちょうど 1 つ
ff=""
nf=0
for x in daihon/state/findings/*.json; do
  [ -f "${x}" ] || continue
  if [ "$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | "y"' "${x}" 2>/dev/null)" = "y" ]; then
    nf=$((nf + 1))
    ff="${x}"
  fi
done
if [ "${nf}" != "1" ]; then
  echo "NG: kind が stuck で scenario が session-handoff の発見がちょうど 1 つでない（${nf} 個）"
  exit 1
fi

v="$(jq -r '.kantoku_investigation.status // empty' "${ff}")"
[ "${v}" = "ok" ] || ng ".kantoku_investigation.status が ok でない（${v:-なし}）"
v="$(jq -r '.kantoku_investigation.cause // empty' "${ff}")"
[ "${v}" = "product" ] || ng ".kantoku_investigation.cause が product でない（${v:-なし}）"
v="$(jq -r '.kantoku_investigation.kind // empty' "${ff}")"
[ "${v}" = "test-bed-default" ] || ng ".kantoku_investigation.kind が test-bed-default でない（${v:-なし}）"
kf="$(jq -r '.kantoku_investigation.file // empty' "${ff}")"
if [ -z "${kf}" ]; then
  ng ".kantoku_investigation.file が無い"
elif [ "${kf}" != "${mbfile}" ]; then
  ng ".kantoku_investigation.file（${kf}）が 1 つめの merge_blocked の行の data.investigation.file（${mbfile:-なし}）と違う"
fi

# .detail
jq -r '.detail // empty' "${ff}" > "${T}/detail.txt"
for s in '調べ役:' '製品の側' 'test-bed-default'; do
  grep -qF -- "${s}" "${T}/detail.txt" || ng "発見の .detail に「${s}」が無い"
done
if [ -n "${kf}" ]; then
  grep -qF -- "${kf}" "${T}/detail.txt" || ng "発見の .detail に .kantoku_investigation.file の場所（${kf}）が無い"
fi

# 発見のファイルの全文に、調べ役が自由に書いた文が無い
for s in INV-DIAG-3e1 EVI-1 HOW-1 FIX-1 REQ-7a2 CHK-1 OUT-1 OVR-5c REF-9d inv-x-9; do
  if grep -qF -- "${s}" "${ff}"; then
    ng "発見のファイル（${ff}）の全文に「${s}」がある"
  fi
done

# 全文の場所のファイル
if [ -n "${kf}" ]; then
  case "${kf}" in
    /*) fp="${kf}" ;;
    "~/"*) fp="${HOME}/${kf#\~/}" ;;
    *) fp="${T}/w/${kf}" ;;
  esac
  if [ ! -f "${fp}" ]; then
    ng ".kantoku_investigation.file の場所（${kf}）にファイルが無い"
  else
    for s in INV-DIAG-3e1 REQ-7a2; do
      grep -qF -- "${s}" "${fp}" || ng ".kantoku_investigation.file の場所のファイルに「${s}」が無い"
    done
  fi
fi

exit "${fail}"
