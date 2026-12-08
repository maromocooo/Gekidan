#!/usr/bin/env bash
# daihon-check: daemon-limit-any-exit/s1-c4
# def-hash: sha256:e2212e8b9025f29947c717909fcda8d71ba60e9653efe74d26be457711198cbc
# 準備 L のあと、偽の開発役 se.sh が標準エラーに上限の文を出して終了コード 0 で終わったとき、
# デーモンが agent_limit で止まり、detail に当たった文と「終了コード 0」が入るか確かめる。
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


# 偽の開発役 se.sh
cat > "${T}/se.sh" <<SE
#!/bin/sh
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
echo "FAKE-SE-3c9: Usage Limit Reached" >&2
exit 0
SE

if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/se.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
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
kantoku daemon status --json > "${T}/st.json" 2>"${T}/st.err"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $1"; fail=1; }

if ! jq -e . "${T}/st.json" >/dev/null 2>&1; then
  echo "NG: st.json が JSON として読めない: $(head -c 300 "${T}/st.json") / $(tail -n 3 "${T}/st.err" | tr '\n' ' ')"
  exit 1
fi

reason="$(jq -r '.auto_fix.stopped.reason // empty' "${T}/st.json")"
[ "${reason}" = "agent_limit" ] || ng ".auto_fix.stopped.reason が agent_limit でない（$(jq -c '.auto_fix.stopped' "${T}/st.json" | head -c 300)）"

detail="$(jq -r '.auto_fix.stopped.detail // empty' "${T}/st.json")"
for s in "FAKE-SE-3c9" "終了コード 0"; do
  case "${detail}" in
    *"${s}"*) : ;;
    *) ng ".auto_fix.stopped.detail に「${s}」が無い（$(printf '%s' "${detail}" | tr '\n' ' ' | head -c 300)）" ;;
  esac
done

f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff") | .failures][0] // empty' "${T}/st.json" 2>/dev/null)"
[ "${f}" = "0" ] || ng "session-handoff の failures が 0 でない（${f:-無い} / $(jq -c '.auto_fix.repos[0].scenarios' "${T}/st.json" | head -c 300)）"

exit "${fail}"
