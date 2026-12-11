#!/usr/bin/env bash
# daihon-check: fix-tool-unknown-blocks/s3-c1
# def-hash: sha256:3487fc2dd553c8ad443bf99134a020da5344a74b4165254d49d34b973c4aa04d
# 道具をいまのソースと比べられない（unknown）と出たら、デーモンが違うときと同じに .kantoku-guard.json の rebuild を 1 回だけ実行して判定を出し直す
# 準備と流れは daemon-fix-rebuild の s1-c1 と同じ。偽の daihon だけが、$T/rebuilt が無ければ unknown・あれば same を答える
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

# 準備 A（commit の前に tools/daihon-src/lib.rs と .kantoku-guard.json を足し、準備 H をする）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
mkdir -p "${T}/w/tools/daihon-src"
echo x > "${T}/w/tools/daihon-src/lib.rs"
TREAL="$(cd "${T}" && pwd -P)"
printf '{"original_dirs":[],"rebuild":"touch %s/rebuilt; echo rebuilt-ok"}\n' "${TREAL}" > "${T}/w/.kantoku-guard.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く（commit の前に）
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
rm -rf "${H}"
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

# 偽の daihon（build-info --json だけに答える。$T/rebuilt があれば same、無ければ unknown で source_hash_now は null）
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

# state が waiting になるか stopped が null でなくなるまで（最大 40 秒）
i=0
while [ "${i}" -lt 40 ]; do
  done_now="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].state == "waiting") or (.auto_fix.stopped != null)' 2>/dev/null)"
  [ "${done_now}" = "true" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon status --json > "${T}/st.json" 2>"${T}/st.err"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

# 作り直しが走った
[ -e "${T}/rebuilt" ] || ng "\$T/rebuilt が無い（作り直しのコマンドが走っていない）"

# 開発役は 1 回だけ
if [ -f "${T}/calls" ]; then
  n="$(wc -l < "${T}/calls" | tr -d ' ')"
else
  n=0
fi
[ "${n}" = "1" ] || ng "calls がちょうど 1 行でない（${n} 行）"

# デーモンの状況
stopped="$(jq -c '.auto_fix.stopped' "${T}/st.json" 2>/dev/null)"
r_last="$(jq -r '.auto_fix.repos[0].last.scenario // empty' "${T}/st.json" 2>/dev/null)"
r_rebuilt="$(jq -c '.auto_fix.repos[0].last.rebuilt' "${T}/st.json" 2>/dev/null)"
[ "${stopped}" = "null" ] || ng ".auto_fix.stopped が null でない（${stopped}）"
[ "${r_last}" = "session-handoff" ] || ng ".auto_fix.repos[0].last.scenario が session-handoff でない（${r_last}）"
[ "${r_rebuilt}" = "true" ] || ng ".auto_fix.repos[0].last.rebuilt が true でない（${r_rebuilt}）"

if [ "${fail}" -ne 0 ]; then
  echo "--- st.json"
  sed -n '1,80p' "${T}/st.json"
fi
exit "${fail}"
