#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s6-c1
# def-hash: sha256:fedb5f885b16847571f4712959fedafe9a841a3b0afae373ca6e3e16efa9040d
# 待っているあいだにデーモンが打つ git は、錠を取らない（--no-optional-locks か GIT_OPTIONAL_LOCKS=0）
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
# 呼ぶ側の環境に錠を外す値が入っていると確かめにならないので、外しておく
unset GIT_OPTIONAL_LOCKS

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

# 偽の git（呼ばれるたびに記録して本物に渡す）
REAL_GIT="$(command -v git)"
mkdir -p "${T}/gitbin"
cat > "${T}/gitbin/git" <<GIT
#!/bin/sh
echo "locks=\${GIT_OPTIONAL_LOCKS:-} args=\$*" >> "${T}/git.log"
exec "${REAL_GIT}" "\$@"
GIT
chmod +x "${T}/gitbin/git"

# commit していない変更を作る
printf '# local edit\n' >> .daihon.toml

kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! PATH="${T}/gitbin:${PATH}" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
while [ "${i}" -lt 15 ]; do
  r="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${r}" = "dirty" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 5
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

r_reason="$(jq -r '.auto_fix.repos[0].reason // empty' "${T}/st.json" 2>/dev/null)"
[ "${r_reason}" = "dirty" ] || ng "st.json の repos[0].reason が dirty でない（${r_reason}）"
[ -e "${T}/calls" ] && ng "待っているあいだに calls ができた（開発役が呼ばれた）"

if [ ! -f "${T}/git.log" ]; then
  ng "git.log が無い（デーモンが偽の git を呼んでいない）"
else
  ns="$(grep -c ' status' "${T}/git.log" | tr -d ' ')"
  [ "${ns}" -ge 3 ] 2>/dev/null || ng "git.log に ' status' を含む行が 3 行以上ない（${ns} 行）"
  bad="$(awk '{ a = $0; sub(/^.* args=/, "", a); if (!(a ~ /--no-optional-locks/) && !($0 ~ /^locks=0/)) print }' "${T}/git.log" | head -n 1)"
  [ -z "${bad}" ] || ng "git.log に錠を外していない git の行がある（${bad}）"
fi

exit "${fail}"
