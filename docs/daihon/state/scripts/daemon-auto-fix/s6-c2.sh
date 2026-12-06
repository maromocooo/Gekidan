#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s6-c2
# def-hash: sha256:57da713574b8b9e46dd54d4945c12f64de2746793be82a91b13b26fadf3da462
# デーモンが dirty で待っているあいだ、人が打つ git add / git reset が錠のせいで失敗しない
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

# commit していない変更を作る
printf '# local edit\n' >> .daihon.toml

kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
r=""
while [ "${i}" -lt 15 ]; do
  r="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].reason // empty' 2>/dev/null)"
  [ "${r}" = "dirty" ] && break
  sleep 1
  i=$((i + 1))
done

# 20 秒のあいだ、git add と git reset を交互にくり返す
: > "${T}/git.err"
runs=0
fails=0
end=$(( $(date +%s) + 20 ))
while [ "$(date +%s)" -lt "${end}" ]; do
  if [ $((runs % 2)) -eq 0 ]; then
    git add .daihon.toml 2>>"${T}/git.err" || fails=$((fails + 1))
  else
    git reset -q -- .daihon.toml 2>>"${T}/git.err" || fails=$((fails + 1))
  fi
  runs=$((runs + 1))
done
# 索引に足したままで終わらないよう、最後が add なら戻しておく（数には入れない）
if [ $((runs % 2)) -eq 1 ]; then
  git reset -q -- .daihon.toml 2>>"${T}/git.err" || true
fi

kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${fails}" -eq 0 ] || ng "人の git が ${fails} 回失敗した（打った回数 ${runs}）: $(grep -v '^$' "${T}/git.err" | head -n 1)"
[ "${runs}" -ge 100 ] || ng "20 秒で打った git が 100 回に届かない（${runs} 回）"
if grep -q 'index.lock' "${T}/git.err"; then
  ng "git.err に index.lock がある（$(grep 'index.lock' "${T}/git.err" | head -n 1)）"
fi
r_reason="$(jq -r '.auto_fix.repos[0].reason // empty' "${T}/st.json" 2>/dev/null)"
[ "${r_reason}" = "dirty" ] || ng "st.json の repos[0].reason が dirty でない（${r_reason}）"
[ -e "${T}/calls" ] && ng "待っているあいだに calls ができた（開発役が呼ばれた）"
last_line="$(tail -n 1 .daihon.toml)"
[ "${last_line}" = "# local edit" ] || ng ".daihon.toml の最後の行が # local edit でない（${last_line}）"

exit "${fail}"
