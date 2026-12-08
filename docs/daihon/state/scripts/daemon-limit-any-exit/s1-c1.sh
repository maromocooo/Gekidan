#!/usr/bin/env bash
# daihon-check: daemon-limit-any-exit/s1-c1
# def-hash: sha256:707488b7f344a8dc0ca30b75e0c89a8a2b30f2fa8382338dcc7bf953962cace0
# 準備 L（準備 A ＋ 準備 E の偽の claude/codex）のあと、Claude Code が終了コード 0 で
# is_error:true の上限の文を返したとき、デーモンが agent_limit で止まるか確かめる。
set -u

ROOT="$(pwd)"
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない"
  exit 77
fi

T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

# 準備 A
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

cat > "${T}/fix.sh" <<FIX
#!/bin/sh
echo call >> "${T}/calls"
echo "\${DAIHON_AGENT:-}" >> "${T}/marks"
touch fixed.txt
echo "KANTOKU_SUMMARY: fixed.txt を足した"
FIX
cat > "${T}/noop.sh" <<NOOP
#!/bin/sh
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
NOOP
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

# 準備 E と同じ偽の claude と codex
mkdir -p "${T}/bin"
for name in claude codex; do
  cat > "${T}/bin/${name}" <<EOF
#!/bin/sh
if [ "\${1:-}" = "--version" ]; then
  echo "0.0.0 (fake)"
  exit 0
fi
echo "${name}" >> "${T}/calls"
cat "${T}/${name}.out" 2>/dev/null
if [ -f "${T}/${name}.err" ]; then cat "${T}/${name}.err" >&2; fi
if [ -f "${T}/${name}.exit" ]; then exit "\$(cat "${T}/${name}.exit")"; fi
exit 0
EOF
  chmod +x "${T}/bin/${name}"
done
export PATH="${T}/bin:${PATH}"

cat > "${T}/claude.out" <<'EOF'
{"type":"system","subtype":"init","model":"fake"}
{"type":"assistant","message":{"content":[{"type":"text","text":"FAKE-MID-2e6 を始めます"}]}}
{"type":"result","subtype":"success","is_error":true,"api_error_status":429,"api_error":"usage_limit_reached","result":"FAKE-ERR-41a: hit your session limit"}
EOF

if ! kantoku auto-fix --enable --worker claude --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
while [ "${i}" -lt 40 ]; do
  s="$(kantoku daemon status --json 2>/dev/null | jq -c '.auto_fix.stopped' 2>/dev/null)"
  if [ -n "${s}" ] && [ "${s}" != "null" ]; then
    break
  fi
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>"${T}/st.err"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $1"; fail=1; }

if ! jq -e . "${T}/st.json" >/dev/null 2>&1; then
  echo "NG: st.json が JSON として読めない: $(head -c 300 "${T}/st.json") / $(tail -n 3 "${T}/st.err" | tr '\n' ' ')"
  exit 1
fi

reason="$(jq -r '.auto_fix.stopped.reason // empty' "${T}/st.json")"
[ "${reason}" = "agent_limit" ] || ng ".auto_fix.stopped.reason が agent_limit でない（$(jq -c '.auto_fix.stopped' "${T}/st.json")）"

detail="$(jq -r '.auto_fix.stopped.detail // empty' "${T}/st.json")"
for s in "hit your session limit" "FAKE-ERR-41a" "終了コード 0"; do
  case "${detail}" in
    *"${s}"*) : ;;
    *) ng ".auto_fix.stopped.detail に「${s}」が無い（$(printf '%s' "${detail}" | tr '\n' ' ' | head -c 300)）" ;;
  esac
done

f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .failures][0] // empty' "${T}/st.json" 2>/dev/null)"
[ "${f}" = "0" ] || ng "session-handoff の failures が 0 でない（${f:-無い} / $(jq -c '.auto_fix.repos[0].scenarios' "${T}/st.json")）"

calls=0
if [ -f "${T}/calls" ]; then calls="$(wc -l < "${T}/calls" | tr -d ' ')"; fi
[ "${calls}" = "1" ] || ng "\$T/calls が 1 行でない（${calls} 行）"

N="${T}/w/.kantoku/notifications.jsonl"
if [ ! -f "${N}" ]; then
  ng ".kantoku/notifications.jsonl が無い"
else
  lim="$(jq -c 'select(.kind == "auto_fix" and .data.reason == "agent_limit")' "${N}" 2>/dev/null)"
  if [ -z "${lim}" ]; then
    ng "知らせに kind が auto_fix で data.reason が agent_limit の行が無い"
  else
    case "${lim}" in
      *FAKE-ERR-41a*) : ;;
      *) ng "agent_limit の知らせの行に FAKE-ERR-41a が無い（$(printf '%s' "${lim}" | head -c 300)）" ;;
    esac
  fi
  wf="$(jq -c 'select(.data.reason? == "worker_failed")' "${N}" 2>/dev/null)"
  [ -z "${wf}" ] || ng "知らせに data.reason が worker_failed の行がある（$(printf '%s' "${wf}" | head -c 300)）"
fi

exit "${fail}"
