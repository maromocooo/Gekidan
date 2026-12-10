#!/usr/bin/env bash
# daihon-check: stuck-materials/s3-c1
# def-hash: sha256:2bda6036406c0ce1def811199e56c6ae2624e6f553ddbe23c50ea0140399bbb5
# count_unplaced を true にして、置かれなかった下書きだけで session-start が止まったとき、
# 詰まりの発見の .detail に .kantoku/verify/unplaced/ の下書きの場所が並ぶか。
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

# 準備（fix-unplaced-not-failed の s2-c1 と同じ。auto-fix.json だけこのチェックの値にする）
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
printf '%s\n' '{"runs_per_day":10,"run_time":"2m","poll":"1s","count_unplaced":true}' > "${T}/s/auto-fix.json"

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

# session-start の stopped が true になるまで（最大 300 秒）待つ
stopped=""
i=0
while [ "${i}" -lt 300 ]; do
  stopped="$(kantoku daemon status --json 2>/dev/null | jq -r '[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-start") | .stopped][0] // empty' 2>/dev/null)"
  [ "${stopped}" = "true" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

if [ "${stopped}" != "true" ]; then
  echo "NG: 300 秒待っても session-start の stopped が true にならない（${stopped:-なし}）"
  exit 1
fi

fail=0
ng() { echo "NG: $*"; fail=1; }

# --- kind=stuck・scenario=session-start・kantoku_auto_fix_stopped のある発見がちょうど 1 つ
: > "${T}/hits.txt"
for f in daihon/state/findings/*.json; do
  [ -f "${f}" ] || continue
  if jq -e 'select(.kind == "stuck" and .scenario == "session-start" and has("kantoku_auto_fix_stopped"))' "${f}" >/dev/null 2>&1; then
    printf '%s\n' "${f}" >> "${T}/hits.txt"
  fi
done
hn="$(grep -c . "${T}/hits.txt" || true)"
if [ "${hn}" != "1" ]; then
  echo "NG: kind が stuck で scenario が session-start で kantoku_auto_fix_stopped のある発見がちょうど 1 つでない（${hn} 個）"
  exit 1
fi
ff="$(head -n 1 "${T}/hits.txt")"

jq -r '.detail // empty' "${ff}" > "${T}/detail.txt"
[ -s "${T}/detail.txt" ] || ng "発見の .detail が空"

# --- .detail に .kantoku/verify/unplaced/…sh の場所が 1 つ以上あり、そのファイルがある
LC_ALL=C grep -oE '\.kantoku/verify/unplaced/[A-Za-z0-9._/~+=@-]*\.sh' "${T}/detail.txt" | sort -u > "${T}/d_unplaced.txt"
if [ ! -s "${T}/d_unplaced.txt" ]; then
  ng ".detail に .kantoku/verify/unplaced/ で始まり .sh で終わる場所が無い"
else
  while IFS= read -r p; do
    [ -f "${p}" ] || ng ".detail の ${p} のファイルが無い"
  done < "${T}/d_unplaced.txt"
fi

# --- .detail に伏せ字にしていない元の文字が無い
if grep -qF "${SECRET}" "${T}/detail.txt"; then
  ng ".detail に伏せ字にしていない元の文字が出ている"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- detail（先頭 40 行）"
  head -n 40 "${T}/detail.txt"
fi
exit "${fail}"
