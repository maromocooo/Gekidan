#!/usr/bin/env bash
# daihon-check: fix-tool-unknown-blocks/s3-c2
# def-hash: sha256:bda3051624ce4b41092b90e0c09f37aafac61ad20840d1aeb5e23937e69ed7cb
# 道具を比べられない（unknown）ままで、作り直しても比べられないなら、デーモン全体を tool_stale で止め、detail に道具の名前と作り直しの出力が入る
# 準備と流れは daemon-fix-rebuild の s1-c2 と同じ。偽の daihon だけが s3-c1 と同じもの（$T/rebuilt は作られないので、いつも unknown）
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

# daemon-fix-rebuild の s1-c2 と同じ準備（.kantoku-guard.json の rebuild は echo rebuild-tried-4e1）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
mkdir -p "${T}/w/tools/daihon-src"
echo x > "${T}/w/tools/daihon-src/lib.rs"
printf '%s\n' '{"original_dirs":[],"rebuild":"echo rebuild-tried-4e1"}' > "${T}/w/.kantoku-guard.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

cat > "${T}/fix.sh" <<FIX
#!/bin/sh
echo call >> "${T}/calls"
echo "\${DAIHON_AGENT:-}" >> "${T}/marks"
touch fixed.txt
echo "KANTOKU_SUMMARY: fixed.txt を足した"
FIX
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

# 偽の daihon（s3-c1 と同じ。build-info --json だけに答える。$T/rebuilt があれば same、無ければ unknown で source_hash_now は null）
real_src="$(cd "${T}/w/tools/daihon-src" && pwd -P)"
a64="$(printf 'a%.0s' $(seq 1 64))"
mkdir -p "${T}/bin"
cat > "${T}/bin/daihon" <<EOF
#!/bin/sh
if [ "\$#" -eq 2 ] && [ "\$1" = "build-info" ] && [ "\$2" = "--json" ]; then
  if [ -e "${T}/rebuilt" ]; then
    printf '%s\n' '{"name":"daihon","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"${real_src}","source_hash":"sha256:${a64}","source_hash_now":"sha256:${a64}","source_check":"same"}'
  else
    printf '%s\n' '{"name":"daihon","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"${real_src}","source_hash":"sha256:${a64}","source_hash_now":null,"source_check":"unknown"}'
  fi
  exit 0
fi
exit 2
EOF
chmod +x "${T}/bin/daihon"

# 有効にする
if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/fix.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi

if ! SAMPLE_CLI_FULL=1 PATH="${T}/bin:${PATH}" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

# stopped が null でなくなるまで（最大 40 秒）
i=0
while [ "${i}" -lt 40 ]; do
  done_now="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.stopped != null' 2>/dev/null)"
  [ "${done_now}" = "true" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon status --json > "${T}/st.json" 2>"${T}/st.err"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

# 止まりの理由と中身
s_reason="$(jq -r '.auto_fix.stopped.reason // empty' "${T}/st.json" 2>/dev/null)"
s_detail="$(jq -r '.auto_fix.stopped.detail // empty' "${T}/st.json" 2>/dev/null)"
[ "${s_reason}" = "tool_stale" ] || ng ".auto_fix.stopped.reason が tool_stale でない（${s_reason:-なし}）"
printf '%s' "${s_detail}" | grep -qF -- "daihon" || ng ".auto_fix.stopped.detail に daihon が無い（${s_detail}）"
printf '%s' "${s_detail}" | grep -qF -- "rebuild-tried-4e1" || ng ".auto_fix.stopped.detail に rebuild-tried-4e1 が無い（${s_detail}）"

# 入れられずに終わった回に数えない
f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0] | if . == null then "" else (.failures | tostring) end' "${T}/st.json" 2>/dev/null)"
[ "${f}" = "0" ] || ng "st.json で session-handoff の failures が 0 でない（${f:-なし}）"

# 開発役は 1 回だけ
if [ -f "${T}/calls" ]; then
  n="$(wc -l < "${T}/calls" | tr -d ' ')"
else
  n=0
fi
[ "${n}" = "1" ] || ng "calls がちょうど 1 行でない（${n} 行）"

if [ "${fail}" -ne 0 ]; then
  echo "--- st.json"
  sed -n '1,80p' "${T}/st.json"
fi
exit "${fail}"
