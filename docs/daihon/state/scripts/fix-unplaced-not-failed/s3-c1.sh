#!/usr/bin/env bash
# daihon-check: fix-unplaced-not-failed/s3-c1
# def-hash: sha256:a464f7b3714573322107c73ed3f6da18bccf6f724da1e5d6312b78958a5f557d
# auto-fix.json に "count_unplaced":true を足すと、置かれなかった回もデーモンが今までどおり
# merge_blocked として数え（発見は置かない）、知らせの本文で「確かめられなかった」
# 「再実行用スクリプトが置かれなかった」と言い分けるかを確かめる。
# 絶対パスの文字列は、このスクリプト自身が検査に当たらないよう、分けてつないで作る。
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku jq git; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない"; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が見つからない"; exit 77; }
[ -x "${ROOT}/Daihon/examples/sample-project/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; }

# --- 準備 A（daemon-auto-fix の s1-c1）
T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${PATH}"

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

mkdir -p "${T}/s" "${T}/strong"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-start","checks":[],"at":"2026-12-09T00:00:00+09:00","reason":"build"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }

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

# s2-c1 の上限に "count_unplaced":true を足す
printf '%s\n' '{"runs_per_day":10,"run_time":"2m","poll":"1s","count_unplaced":true}' > "${T}/s/auto-fix.json"

# --- 偽の強いモデル（script-reject-keep-draft の s1-c1 と同じ）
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

# --- 有効にして、デーモンを起こす
if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 > "${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! FAKE_MODE=abspath SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/strong/fake-strong.sh" \
  kantoku daemon start > "${T}/start.out" 2>&1 < /dev/null; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

N=".kantoku/notifications.jsonl"
got=0
i=0
while [ "${i}" -lt 90 ]; do
  if [ -f "${N}" ] && jq -e 'select(.kind == "auto_fix")' "${N}" >/dev/null 2>&1; then
    got=1
    break
  fi
  sleep 1
  i=$((i + 1))
done
if [ "${got}" -eq 1 ]; then
  sleep 3
fi
kantoku daemon status --json > "${T}/st.json" 2> "${T}/st.err"
kantoku daemon stop >/dev/null 2>&1

ok=1
fail() { echo "NG: $1"; ok=0; }

if [ "${got}" -ne 1 ]; then
  fail "90 秒待っても notifications.jsonl に kind が auto_fix の行ができない"
else
  # --- 期待 1: 最初の auto_fix の行
  first="$(jq -c 'select(.kind == "auto_fix")' "${N}" 2>/dev/null | head -n 1)"
  reason="$(printf '%s\n' "${first}" | jq -r '.data.reason // empty')"
  scen="$(printf '%s\n' "${first}" | jq -r '.data.scenario // empty')"
  echo "最初の auto_fix の行: reason=${reason:-なし} scenario=${scen:-なし}"
  [ "${reason}" = "merge_blocked" ] || fail "最初の auto_fix の行の data.reason が merge_blocked でない（${reason:-なし}）"
  [ "${scen}" = "session-start" ] || fail "最初の auto_fix の行の data.scenario が session-start でない（${scen:-なし}）"
  case "${first}" in
    *確かめられなかった*) ;;
    *) fail "最初の auto_fix の行に「確かめられなかった」が無い" ;;
  esac
  case "${first}" in
    *再実行用スクリプトが置かれなかった*) ;;
    *) fail "最初の auto_fix の行に「再実行用スクリプトが置かれなかった」が無い" ;;
  esac
fi

# --- 期待 2: data.reason が script_unplaced の行が無い
if [ -f "${N}" ]; then
  nu="$(jq -c 'select(.data.reason? == "script_unplaced")' "${N}" 2>/dev/null | wc -l | tr -d ' ')"
  [ "${nu}" = "0" ] || fail "data.reason が script_unplaced の行がある（${nu} 行）"
fi

# --- 期待 3: st.json で session-start の failures が 1 以上
fails="$(jq -r '
  [ .auto_fix.repos[]?.scenarios
    | if type == "array" then .[] | select(.scenario == "session-start" or .name == "session-start")
      elif type == "object" then .["session-start"] // empty
      else empty end
    | .failures ] | first // empty' "${T}/st.json" 2>/dev/null)"
echo "session-start の failures=${fails:-なし}"
case "${fails}" in
  ''|*[!0-9]*) fail "st.json に session-start の failures が無い（${fails:-なし}）" ;;
  *) [ "${fails}" -ge 1 ] || fail "st.json の session-start の failures が 1 以上でない（${fails}）" ;;
esac

# --- 期待 4: kind が stuck で scenario が session-start の発見が無い
ns=0
for f in daihon/state/findings/*.json; do
  [ -f "${f}" ] || continue
  if jq -e 'select(.kind == "stuck" and .scenario == "session-start")' "${f}" >/dev/null 2>&1; then
    ns=$((ns + 1))
  fi
done
[ "${ns}" -eq 0 ] || fail "daihon/state/findings/ に kind が stuck で scenario が session-start の発見がある（${ns} 個）"

if [ "${ok}" -ne 1 ]; then
  echo "--- notifications.jsonl"
  [ -f "${N}" ] && sed 's/some''one/<x>/g' "${N}" | head -n 10
  echo "--- st.json の auto_fix"
  jq -c '.auto_fix' "${T}/st.json" 2>/dev/null | head -c 2000; echo
  exit 1
fi
echo "通った: count_unplaced=true では最初の知らせが merge_blocked で置かれなかったと言い分け、failures が数えられ、stuck の発見は置かれなかった"
exit 0
