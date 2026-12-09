#!/usr/bin/env bash
# daihon-check: fix-unplaced-not-failed/s2-c1
# def-hash: sha256:62883bc6e47cdcf067dca6819d4577419f2aef198b42afe274149c1d910c2fa5
# デーモンが回した 1 本で、通っていないのが置かれなかった s1-c3 だけのとき、
# 入れられずに終わった回に数えず、script_unplaced の知らせを 1 回だけ出し、詰まりの発見を 1 つ置くか。
# 絶対パスの文字列は、このスクリプト自身が検査に当たらないよう、分けてつないで作る。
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

SECRET="some""one"

# 準備 A（fix-queue.json と auto-fix.json はこのチェックの値にする）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-start","checks":[],"at":"2026-12-09T00:00:00+09:00","reason":"build"}]}' > "${T}/w/daihon/state/fix-queue.json"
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
printf '%s\n' '{"runs_per_day":10,"run_time":"2m","poll":"1s"}' > "${T}/s/auto-fix.json"

# --- 偽の強いモデル（fix-unplaced-not-failed の s1-c1 と同じ）
mkdir -p "${T}/strong"
cat > "${T}/strong/fake-strong.sh" <<'EOF'
#!/bin/sh
prompt=$(cat)
dir="$(dirname "$0")/prompts"
mkdir -p "$dir"
n=$(ls "$dir" | wc -l | tr -d ' ')
n=$((n + 1))
printf '%s\n' "$prompt" > "$dir/$(printf '%04d' "$n").txt"
case "$prompt" in
  *KANTOKU_VERIFY_RESULT*)
    id=$(printf '%s\n' "$prompt" | sed -n 's/^チェック \([^:]*\):.*/\1/p' | head -n 1)
    k=$(grep -l "^チェック ${id}:" "$dir"/* 2>/dev/null | wc -l | tr -d ' ')
    draft=$(printf '%s\n' "$prompt" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
    mkdir -p "$(dirname "$draft")"
    u="un""set DAIHON_AGENT"
    a="/Us""ers/some""one/w"
    case "${FAKE_MODE:-good}" in
      unset)
        if [ "$k" -le 1 ]; then body="set -euo pipefail; ${u}; echo ok"; else body='set -euo pipefail; echo ok'; fi ;;
      outer)
        body='set -euo pipefail; DAIHON_AGENT=outer-test true; [ -n "${DAIHON_AGENT:-}" ] || true; echo ok' ;;
      abspath)
        body="set -euo pipefail
P=${a}
printf '%s\\n' \"\$P\" >/dev/null
echo ok" ;;
      *)
        body='set -euo pipefail; echo ok' ;;
    esac
    { echo '#!/usr/bin/env bash'
      printf '%s\n' "$prompt" | grep -E '^# (daihon-check|def-hash):' | head -n 2
      printf '%s\n' "$body"; } > "$draft"
    echo 'KANTOKU_VERIFY_RESULT: passed'
    echo 'KANTOKU_VERIFY_SUMMARY: fake: wrote a script' ;;
  *)
    echo 'KANTOKU_SUMMARY: fake: changed nothing' ;;
esac
EOF

kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! FAKE_MODE=abspath SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/strong/fake-strong.sh" \
  kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

has_unplaced() {
  [ -f .kantoku/notifications.jsonl ] || return 1
  jq -R -c 'fromjson? | select(.data.reason? == "script_unplaced")' .kantoku/notifications.jsonl 2>/dev/null | grep -q .
}
# merge_blocked か scenario_stopped の行が出たら、期待（その行が無い）はもう成り立たないので待つのをやめる
has_blocked() {
  [ -f .kantoku/notifications.jsonl ] || return 1
  jq -R -c 'fromjson? | select(.data.reason? == "merge_blocked" or .data.reason? == "scenario_stopped")' .kantoku/notifications.jsonl 2>/dev/null | grep -q .
}
i=0
while [ "${i}" -lt 90 ]; do
  has_unplaced && break
  has_blocked && break
  sleep 1
  i=$((i + 1))
done
sleep 5
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

notes="${T}/notes.jsonl"
cp .kantoku/notifications.jsonl "${notes}" 2>/dev/null || : > "${notes}"

# --- 知らせ: kind=auto_fix・reason=script_unplaced がちょうど 1 行
su="$(jq -R -c 'fromjson? | select(.kind? == "auto_fix" and .data.reason? == "script_unplaced")' "${notes}" 2>/dev/null)"
su_n="$(printf '%s' "${su}" | grep -c . || true)"
if [ "${su_n}" != "1" ]; then
  ng "notifications.jsonl に kind=auto_fix・data.reason=script_unplaced の行がちょうど 1 つでない（${su_n} 行）"
else
  sc="$(printf '%s\n' "${su}" | jq -r '.data.scenario // empty')"
  [ "${sc}" = "session-start" ] || ng "script_unplaced の行の data.scenario が session-start でない（${sc:-なし}）"
  for w in 'session-start/s1-c3' '確かめられなかった' '再実行用スクリプトが置かれなかった' '.kantoku/verify/'; do
    printf '%s\n' "${su}" | grep -qF -- "${w}" || ng "script_unplaced の行に「${w}」が無い"
  done
  if printf '%s\n' "${su}" | grep -qF '入れられずに終わった回'; then
    ng "script_unplaced の行に「入れられずに終わった回」がある"
  fi
fi

# --- 知らせ: merge_blocked・scenario_stopped の行が無い
bad_n="$(jq -R -c 'fromjson? | select(.data.reason? == "merge_blocked" or .data.reason? == "scenario_stopped")' "${notes}" 2>/dev/null | grep -c . || true)"
[ "${bad_n}" = "0" ] || ng "notifications.jsonl に data.reason が merge_blocked か scenario_stopped の行がある（${bad_n} 行）"

# --- st.json
sel='[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-start")][0]'
f="$(jq -r "${sel} | .failures | tostring" "${T}/st.json" 2>/dev/null)"
[ "${f}" = "0" ] || ng "st.json で session-start の failures が 0 でない（${f:-なし}）"
s="$(jq -r "${sel} | .stopped | tostring" "${T}/st.json" 2>/dev/null)"
[ "${s}" = "false" ] || ng "st.json で session-start の stopped が false でない（${s:-なし}）"
runs="$(jq -r '.auto_fix.runs_today | tostring' "${T}/st.json" 2>/dev/null)"
[ "${runs}" = "1" ] || ng "st.json の .auto_fix.runs_today が 1 でない（${runs:-なし}）"
stp="$(jq -r 'if (.auto_fix | has("stopped")) then (.auto_fix.stopped | tojson) else "（キーが無い）" end' "${T}/st.json" 2>/dev/null)"
[ "${stp}" = "null" ] || ng "st.json の .auto_fix.stopped が null でない（${stp:-なし}）"

# --- 発見: kind=stuck・scenario=session-start がちょうど 1 行
fl=""
if ls daihon/state/findings/*.json >/dev/null 2>&1; then
  fl="$(jq -r 'select(.kind == "stuck" and .scenario == "session-start") | "\(.id) \(.summary) \(.detail // "")"' daihon/state/findings/*.json 2>/dev/null)"
fi
fl_n="$(printf '%s\n' "${fl}" | grep -c . || true)"
if [ "${fl_n}" != "1" ]; then
  ng "kind=stuck・scenario=session-start の発見の行がちょうど 1 行でない（${fl_n} 行）"
else
  for w in '再実行用スクリプトが置かれなかった' 'session-start/s1-c3' '.kantoku/verify/' 'P=~/w' 'sakka consult --finding'; do
    printf '%s\n' "${fl}" | grep -qF -- "${w}" || ng "発見の行に「${w}」が無い"
  done
  if printf '%s\n' "${fl}" | grep -qF "${SECRET}"; then
    ng "発見の行に伏せ字にしていない元の文字が出ている"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- notifications（auto_fix の行）"
  jq -R -c 'fromjson? | select(.kind? == "auto_fix") | {reason: .data.reason, scenario: .data.scenario}' "${notes}" 2>/dev/null | head -n 10
  echo "--- st.json .auto_fix"
  jq -c '{runs_today: .auto_fix.runs_today, stopped: .auto_fix.stopped, scenarios: .auto_fix.repos[0].scenarios}' "${T}/st.json" 2>/dev/null
fi
exit "${fail}"
