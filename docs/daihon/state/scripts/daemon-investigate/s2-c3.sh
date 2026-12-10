#!/usr/bin/env bash
# daihon-check: daemon-investigate/s2-c3
# def-hash: sha256:dc89a0d0e972d10cec48e4806ef2da6f6280c49923c86bbbd534b2ea0026ae54
# investigate.json が無いとき・on が空の並びのときは、デーモンは調べ役を呼ばず、今までどおりに知らせを書く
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

T=""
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

# s2-c1 と同じ準備（daemon-auto-fix の s1-c1 の準備 A、runs_per_day は 1、偽の調べ役）
prepare() {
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
  printf '%s\n' '{"runs_per_day":1,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"
  printf '%s\n' '{"timeout":"30s"}' > "${T}/s/investigate.json"

  cat > "${T}/inv.sh" <<EOF
T="${T}"
EOF
  cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
n=$(wc -l < "${T}/inv.calls" | tr -d ' ')
cat > "${T}/inv.prompt.${n}"
emit() {
  if [ "${1}" = noreq ]; then
    printf '{"cause":"product","kind":"test-bed-default","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
  else
    printf '{"cause":"product","kind":"test-bed-default","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
  fi
}
case "${FAKE_INV:-ok}" in
  ok) echo "調べた"; emit ok ;;
  noreq) echo "調べた"; emit noreq ;;
  write) : > inv-wrote.txt; echo "調べた"; emit ok ;;
  slow) echo $$ > "${T}/inv.pid"; sleep 60 ;;
esac
EOF
}

# s2-c1 と同じ（FAKE_INV は付けない）auto-fix --enable と daemon start、daily_limit まで待って止め、確かめる
run_and_check() {
  label="${1}"
  if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
    ng "${label}: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
    return
  fi
  if ! KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
    ng "${label}: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
    return
  fi

  reason=""
  i=0
  while [ "${i}" -lt 60 ]; do
    reason="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
    [ "${reason}" = "daily_limit" ] && break
    sleep 1
    i=$((i + 1))
  done
  kantoku daemon stop >/dev/null 2>&1

  [ "${reason}" = "daily_limit" ] || ng "${label}: 60 秒待っても .auto_fix.repos[0].reason が daily_limit にならない（${reason:-なし}）"

  # 調べ役は呼ばれていない
  [ -e "${T}/inv.calls" ] && ng "${label}: inv.calls がある（調べ役が呼ばれた）"

  # 知らせ
  lines=""
  if [ -f .kantoku/notifications.jsonl ]; then
    lines="$(jq -R -c 'fromjson? | select(.data.reason == "merge_blocked")' .kantoku/notifications.jsonl 2>/dev/null)"
  fi
  if [ -z "${lines}" ]; then
    nn=0
  else
    nn="$(printf '%s\n' "${lines}" | wc -l | tr -d ' ')"
  fi
  [ "${nn}" = "1" ] || ng "${label}: notifications.jsonl の data.reason が merge_blocked の行がちょうど 1 つでない（${nn} 行）"
  if [ "${nn}" -ge 1 ]; then
    line="$(printf '%s\n' "${lines}" | head -n 1)"
    if printf '%s' "${line}" | jq -r '[.. | strings] | join("\n")' | grep -qF -- '調べ役'; then
      ng "${label}: merge_blocked の行に「調べ役」がある"
    fi
    if printf '%s' "${line}" | jq -e '.data | has("investigation")' >/dev/null 2>&1; then
      ng "${label}: merge_blocked の行に data.investigation がある"
    fi
  fi
}

# 1 つめ: investigate.json を消す
T1="$(mktemp -d)"
T="${T1}"
prepare
rm "${T}/s/investigate.json"
run_and_check "investigate.json なし"

# 2 つめ: 新しい $T で、on を空の並びにする
cd / || true
T2="$(mktemp -d)"
T="${T2}"
prepare
printf '%s\n' '{"timeout":"30s","on":[]}' > "${T}/s/investigate.json"
run_and_check "on が空の並び"

exit "${fail}"
