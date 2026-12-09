#!/usr/bin/env bash
# daihon-check: fix-unplaced-not-failed/s2-c2
# def-hash: sha256:e7be5b594de6466eeb31bd02d5c9a5dcb0c8a883c6267132e730a89016c09aa8
# 置かれなかったので確かめられなかった回のあと、デーモンは仕分けまでそのシナリオを選ばず
# （runs_today が 1 のまま）、triage.md で仕分けたら、またそのシナリオを選ぶ（runs_today が 2）かを確かめる。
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
[ -x "${ROOT}/Daihon/examples/sample-project/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; }

# --- 準備 A（daemon-auto-fix の s1-c1）
T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
# s2-c1 の違い: fix-queue.json と auto-fix.json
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

if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! FAKE_MODE=abspath SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/strong/fake-strong.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

runs_today() {
  kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.runs_today' 2>/dev/null
}

# --- script_unplaced の行ができるまで待つ（最大 90 秒、1 秒おき）
N=".kantoku/notifications.jsonl"
seen=0
i=0
while [ "${i}" -lt 90 ]; do
  if [ -f "${N}" ] && jq -e -s 'any(.[]; (.data.reason // "") == "script_unplaced")' "${N}" >/dev/null 2>&1; then
    seen=1
    break
  fi
  # そのシナリオが止められたら、もう回らないので script_unplaced の行は来ない（待ち切らずに抜ける）
  if [ -f "${N}" ] && jq -e -s 'any(.[]; (.data.reason // "") == "scenario_stopped")' "${N}" >/dev/null 2>&1; then
    break
  fi
  sleep 1
  i=$((i + 1))
done
if [ "${seen}" -ne 1 ]; then
  reasons="$( [ -f "${N}" ] && jq -r '"\(.kind)/\(.data.reason // "")"' "${N}" 2>/dev/null | tr '\n' ' ')"
  echo "NG: data.reason が script_unplaced の知らせの行ができない（待った秒数: ${i}、あった行: ${reasons:-なし}、runs_today=$(runs_today)）"
  exit 1
fi

# --- 仕分けるまでの 10 秒のあいだ runs_today が 1 のまま
fail=0
bad=""
i=0
while [ "${i}" -le 10 ]; do
  r="$(runs_today)"
  if [ "${r}" != "1" ]; then
    bad="${bad} ${i}秒=${r:-読めない}"
  fi
  [ "${i}" -lt 10 ] && sleep 1
  i=$((i + 1))
done
if [ -n "${bad}" ]; then
  echo "NG: 仕分けるまでの 10 秒のあいだ .auto_fix.runs_today が 1 のままでない（${bad} ）"
  fail=1
fi

# --- 置かれた発見の id を取り、triage.md で仕分ける
id="$(jq -r 'select(.kind == "stuck" and .scenario == "session-start") | .id' daihon/state/findings/*.json 2>/dev/null | head -n 1)"
if [ -z "${id}" ]; then
  echo "NG: kind が stuck で scenario が session-start の発見が無いので、仕分けられない"
  exit 1
fi
printf -- '- \x60%s\x60 [declined]: 試し。チェックの文はこのままにする\n' "${id}" >> daihon/triage.md
if ! { git add -A daihon/triage.md && git -c user.name=t -c user.email=t@example.invalid commit -qm triage; }; then
  echo "NG: triage.md の commit ができない"
  exit 1
fi

# --- 仕分けたあと runs_today が 2 になるまで待つ（最大 90 秒、1 秒おき）
got=""
i=0
while [ "${i}" -lt 90 ]; do
  got="$(runs_today)"
  [ "${got}" = "2" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

if [ "${got}" != "2" ]; then
  echo "NG: 仕分けたあと 90 秒待っても .auto_fix.runs_today が 2 にならない（最後の値: ${got:-読めない}）"
  fail=1
fi
[ "${fail}" -eq 0 ] && echo "通った: 仕分けるまで runs_today は 1 のまま、仕分けたあと 2 になった"
exit "${fail}"
