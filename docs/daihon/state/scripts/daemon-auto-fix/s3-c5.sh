#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s3-c5
# def-hash: sha256:6641acb24f8831ef5406774d86e59e17134187fb88638ba1029105a5f43d0d9e
# 道具がいまのソースと違うと出たら、理由を tool_stale にしてデーモン全体を止める（数えない）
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
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT があると kantoku auto-fix の書き換えが受け付けられないので、この環境では確かめられない"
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

# tools/daihon-src/lib.rs（1 行）を足して commit する
mkdir -p "${T}/w/tools/daihon-src"
echo x > "${T}/w/tools/daihon-src/lib.rs"
git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm tools || { echo "NG: tools/daihon-src の commit ができない"; exit 1; }
real_src="$(cd "${T}/w/tools/daihon-src" && pwd -P)"

# fix-tool-fresh の s2-c1 と同じ形の偽の daihon
a64="$(printf 'a%.0s' $(seq 1 64))"
b64="$(printf 'b%.0s' $(seq 1 64))"
mkdir -p "${T}/bin"
cat > "${T}/bin/daihon" <<EOF
#!/bin/sh
if [ "\$#" -eq 2 ] && [ "\$1" = "build-info" ] && [ "\$2" = "--json" ]; then
  printf '%s\n' '{"name":"daihon","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"${real_src}","source_hash":"sha256:${a64}","source_hash_now":"sha256:${b64}","source_check":"different"}'
  exit 0
fi
exit 2
EOF
chmod +x "${T}/bin/daihon"

kantoku auto-fix --enable --worker "cmd:sh ${T}/fix.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 PATH="${T}/bin:${PATH}" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
while [ "${i}" -lt 30 ]; do
  s="$(kantoku daemon status --json 2>/dev/null | jq -c '.auto_fix.stopped // empty' 2>/dev/null)"
  [ -n "${s}" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

reason="$(jq -r '.auto_fix.stopped.reason // empty' "${T}/st.json" 2>/dev/null)"
[ "${reason}" = "tool_stale" ] || ng "st.json の .auto_fix.stopped.reason が tool_stale でない（${reason:-なし}）"

detail="$(jq -r '.auto_fix.stopped.detail // empty | if type == "string" then . else tojson end' "${T}/st.json" 2>/dev/null)"
case "${detail}" in
  *daihon*) ;;
  *) ng "st.json の .auto_fix.stopped.detail に daihon が無い（${detail:-なし}）" ;;
esac

f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0] | if . == null then "" else (.failures | tostring) end' "${T}/st.json" 2>/dev/null)"
[ "${f}" = "0" ] || ng "st.json で session-handoff の failures が 0 でない（${f:-なし}）"

ts="$(jq -R -r 'fromjson? | select(.data.reason? == "tool_stale") | tojson' .kantoku/notifications.jsonl 2>/dev/null)"
if [ -z "${ts}" ]; then
  ng "notifications.jsonl に data.reason が tool_stale の行が無い"
else
  printf '%s\n' "${ts}" | grep -q 'daihon' || ng "notifications.jsonl の tool_stale の行に daihon が無い"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- st.json の auto_fix"
  jq -c '.auto_fix' "${T}/st.json" 2>/dev/null | head -c 2000; echo
  echo "--- notifications.jsonl"
  tail -n 5 .kantoku/notifications.jsonl 2>/dev/null
fi
exit "${fail}"
