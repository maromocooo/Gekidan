#!/usr/bin/env bash
# daihon-check: fix-unplaced-not-failed/s3-c2
# def-hash: sha256:3fafdccb17a1521513372b08ee8e8d02c3470a2d79d06a956be4a07db868685b
# 置かれなかったチェック（s1-c3）のほかに、確かめて落ちたチェック（足した s2-c2）が混ざった回は、
# デーモンが今までどおり merge_blocked として数え、script_unplaced も stuck の発見も出さないかを確かめる。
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

# 準備 A（daemon-auto-fix の s1-c1）
T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

mkdir -p "${T}/s" "${T}/strong"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
# s2-c1 の違い: 順番待ちは session-start（reason: build）
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-start","checks":[],"at":"2026-12-09T00:00:00+09:00","reason":"build"}]}' > "${T}/w/daihon/state/fix-queue.json"
# s3-c2 の違い: script-keep-mark の s1-c1 と同じ s2-c2 の行を足す（commit の前に）
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> "${T}/w/daihon/scenarios/session-start.md"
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
# s2-c1 の上限の設定
printf '%s\n' '{"runs_per_day":10,"run_time":"2m","poll":"1s"}' > "${T}/s/auto-fix.json"

# 偽の強いモデル（s1-c1 と同じ。FAKE_MODE=mixed を足す）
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
    result=passed
    abs="set -euo pipefail
P=${a}
printf '%s\\n' \"\$P\" >/dev/null
echo ok"
    case "${FAKE_MODE:-good}" in
      unset)
        if [ "$k" -le 1 ]; then body="set -euo pipefail; ${u}; echo ok"; else body='set -euo pipefail; echo ok'; fi ;;
      outer)
        body='set -euo pipefail; DAIHON_AGENT=outer-test true; [ -n "${DAIHON_AGENT:-}" ] || true; echo ok' ;;
      abspath)
        body="$abs" ;;
      mixed)
        case "$prompt" in
          *"チェック s2-c2:"*)
            body="set -euo pipefail; echo 'NG: まだ作っていない'; exit 1"
            result=failed ;;
          *)
            body="$abs" ;;
        esac ;;
      *)
        body='set -euo pipefail; echo ok' ;;
    esac
    { echo '#!/usr/bin/env bash'
      printf '%s\n' "$prompt" | grep -E '^# (daihon-check|def-hash):' | head -n 2
      printf '%s\n' "$body"; } > "$draft"
    if [ "$result" = failed ]; then
      echo 'KANTOKU_VERIFY_RESULT: failed'
      echo 'KANTOKU_VERIFY_CAUSE: product'
      echo 'KANTOKU_VERIFY_SUMMARY: fake: まだ作っていない'
    else
      echo 'KANTOKU_VERIFY_RESULT: passed'
      echo 'KANTOKU_VERIFY_SUMMARY: fake: wrote a script'
    fi ;;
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

if ! FAKE_MODE=mixed SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/strong/fake-strong.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

N=".kantoku/notifications.jsonl"
auto_lines() {
  [ -f "${N}" ] || return 0
  jq -R -c 'fromjson? | select(.kind == "auto_fix")' "${N}" 2>/dev/null
}

i=0
while [ "${i}" -lt 90 ]; do
  [ -n "$(auto_lines)" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>"${T}/st.err"
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

lines="$(auto_lines)"
if [ -z "${lines}" ]; then
  ng "90 秒待っても notifications.jsonl に kind=auto_fix の行ができない"
else
  first="$(printf '%s\n' "${lines}" | head -n 1)"
  r="$(printf '%s' "${first}" | jq -r '.data.reason // empty')"
  s="$(printf '%s' "${first}" | jq -r '.data.scenario // empty')"
  echo "最初の auto_fix: reason=${r} scenario=${s}"
  [ "${r}" = "merge_blocked" ] || ng "最初の auto_fix の行の data.reason が merge_blocked でない（${r:-なし}）"
  [ "${s}" = "session-start" ] || ng "最初の auto_fix の行の data.scenario が session-start でない（${s:-なし}）"
fi
nu="$(auto_lines | jq -c 'select(.data.reason == "script_unplaced")' 2>/dev/null | wc -l | tr -d ' ')"
[ "${nu}" = "0" ] || ng "data.reason が script_unplaced の行がある（${nu} 行）"
# script_unplaced は kind に関わらず無いこと
if [ -f "${N}" ]; then
  na="$(jq -R -c 'fromjson? | select(.data.reason? == "script_unplaced")' "${N}" 2>/dev/null | wc -l | tr -d ' ')"
  [ "${na}" = "0" ] || ng "notifications.jsonl に data.reason が script_unplaced の行がある（${na} 行）"
fi

f="$(jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-start") | .failures][0] // empty' "${T}/st.json" 2>/dev/null)"
echo "st.json の session-start の failures=${f:-なし}"
case "${f}" in
  ''|*[!0-9]*) ng "st.json で session-start の failures が数でない（${f:-なし}）" ;;
  *) [ "${f}" -ge 1 ] || ng "st.json で session-start の failures が 1 以上でない（${f}）" ;;
esac

ns=0
for fj in daihon/state/findings/*.json; do
  [ -f "${fj}" ] || continue
  c="$(jq -r 'select(.kind == "stuck" and .scenario == "session-start") | .id // "x"' "${fj}" 2>/dev/null | wc -l | tr -d ' ')"
  ns=$((ns + c))
done
[ "${ns}" = "0" ] || ng "daihon/state/findings/ に kind=stuck で scenario=session-start の発見がある（${ns} 件）"

if [ "${fail}" -ne 0 ]; then
  echo "--- auto_fix の行"
  printf '%s\n' "${lines}" | head -n 5 | sed 's/some''one/<x>/g'
  exit 1
fi
echo "通った: 落ちたものが混ざった回は merge_blocked で数えられ、script_unplaced も stuck の発見も出なかった"
exit 0
