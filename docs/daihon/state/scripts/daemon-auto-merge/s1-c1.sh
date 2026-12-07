#!/usr/bin/env bash
# daihon-check: daemon-auto-merge/s1-c1
# def-hash: sha256:761a0d2bd22262276a79c1b4ccc0c4382cbe5584e378c9fd16613c1f482cab72
# 判定が merge してよいで締めの一覧が空なら、デーモンはシナリオごとのブランチに commit して dev に merge する（対象の写しで push しない）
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

# 準備 B（準備 A の git init を -b dev にし、commit の前に user を設定する）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く（commit の前に）
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
rm -rf "${H}"
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }
TW_REAL="$(pwd -P)"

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

# 偽の git（呼ばれるたびに cwd と引数を記録して本物に渡す）
REAL_GIT="$(command -v git)"
mkdir -p "${T}/gitbin"
cat > "${T}/gitbin/git" <<GIT
#!/bin/sh
echo "cwd=\$(pwd -P) args=\$*" >> "${T}/git.log"
exec "${REAL_GIT}" "\$@"
GIT
chmod +x "${T}/gitbin/git"

kantoku auto-fix --enable --worker "cmd:sh ${T}/fix.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 PATH="${T}/gitbin:${PATH}" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
while [ "${i}" -lt 60 ]; do
  o="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].last.outcome // empty' 2>/dev/null)"
  [ -n "${o}" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

l_sc="$(jq -r '.auto_fix.repos[0].last.scenario // empty' "${T}/st.json" 2>/dev/null)"
l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
l_br="$(jq -r '.auto_fix.repos[0].last.branch // empty' "${T}/st.json" 2>/dev/null)"
[ "${l_sc}" = "session-handoff" ] || ng "last.scenario が session-handoff でない（${l_sc}）"
[ "${l_out}" = "merged" ] || ng "last.outcome が merged でない（${l_out}）"
[ "${l_br}" = "auto-fix/session-handoff" ] || ng "last.branch が auto-fix/session-handoff でない（${l_br}）"

cur="$(git branch --show-current 2>/dev/null)"
[ "${cur}" = "dev" ] || ng "git branch --show-current が dev でない（${cur}）"

np="$(git log -1 --format=%P dev 2>/dev/null | wc -w | tr -d ' ')"
[ "${np}" = "2" ] || ng "dev の先頭の親が 2 つでない（${np} 個）"

git ls-tree -r --name-only dev 2>/dev/null | grep -qx 'fixed.txt' || ng "dev に fixed.txt が無い"

other="$(git status --porcelain | grep -v '^.. \.kantoku/' || true)"
[ -z "${other}" ] || ng "git status に .kantoku/ で始まらない行がある: $(printf '%s' "${other}" | tr '\n' ' ')"

git rev-parse --verify -q auto-fix/session-handoff >/dev/null 2>&1 || ng "ブランチ auto-fix/session-handoff が無い"

nf=".kantoku/notifications.jsonl"
if [ ! -f "${nf}" ]; then
  ng "${nf} が無い"
else
  hit="$(grep -F 'session-handoff' "${nf}" | grep -F 'auto-fix/session-handoff' | while IFS= read -r line; do
    r="$(printf '%s' "${line}" | jq -r '.data.reason // empty' 2>/dev/null)"
    [ "${r}" = "merged" ] && { echo hit; break; }
  done)"
  [ -n "${hit}" ] || ng "知らせに data.reason が merged で session-handoff と auto-fix/session-handoff を含む行が無い"
fi

nc=0
[ -f "${T}/calls" ] && nc="$(wc -l < "${T}/calls" | tr -d ' ')"
[ "${nc}" = "1" ] || ng "calls がちょうど 1 行でない（${nc} 行）"

# 対象の写しで打たれた push（cwd が写しかその下、または引数に写しの道を含む）
if [ -f "${T}/git.log" ]; then
  badpush="$(awk -v real="${TW_REAL}" -v raw="${T}/w" '
    {
      line = $0
      p = index(line, " args=")
      if (p == 0) next
      cwd = substr(line, 5, p - 5)
      args = substr(line, p + 6)
      n = split(args, ws, /[ \t]+/)
      has = 0
      for (k = 1; k <= n; k++) if (ws[k] == "push") { has = 1; break }
      if (!has) next
      inw = (cwd == real || index(cwd, real "/") == 1)
      if (inw || index(args, raw) > 0 || index(args, real) > 0) { print line; exit }
    }' "${T}/git.log")"
  [ -z "${badpush}" ] || ng "対象の写しで push が打たれた: ${badpush}"
fi

exit "${fail}"
