#!/usr/bin/env bash
# daihon-check: decision-merge-baseline/s2-c1
# def-hash: sha256:36531f8892f53cbe1c84f47f9b142854697305fc387f46a5230bdd65fc19bed4
# s1-c1 と同じ準備（notes.md は足さない）で、1 回目はデーモンが自分で dev に入れる（merged）。
# そのあと s2-c4・s2-c5 を足して偽の強いモデルでスクリプトを置かせ、s2-c5 の記録だけ落ちたものに書き換えて順番待ちに入れて commit し、
# 2 回目の判断待ちの発見で、締めの一覧の「着手前から通っていたもの」の行に s2-c4 があり s2-c3・s2-c5 が無いことを確かめる。
set -u

ROOT="$(pwd)"
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "エージェントの目印（DAIHON_AGENT）がある環境では kantoku auto-fix --enable が断るので確かめられない"
  exit 77
fi
for c in jq git awk; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が無いので確かめられない"; exit 77; }
done
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -x "${ROOT}/.tools/bin/daihon" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -x "${ROOT}/Daihon/examples/sample-project/sample-cli" ]; then
  echo "kantoku・daihon か Daihon/examples の見本が無いので確かめられない"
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
trap 'exit 1' INT TERM

st_json() { kantoku daemon status --json 2>/dev/null; }
first_line() { grep -v '^[[:space:]]*$' "$1" | head -n 1; }

# ---- 準備（s1-c1 と同じ。ただし notes.md は足さない。commit の前に準備 H と s2-c3 の行）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
printf '%s\n' '- [auto] s2-c3: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-handoff.md
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }

# ---- 偽の開発役（1 回目は fixed.txt だけ、2 回目からは fixed2.txt だけ）
cat > "${T}/two.sh" <<DOC
#!/bin/sh
if [ ! -f "${T}/calls" ]; then
  touch fixed.txt
  echo call >> "${T}/calls"
  echo "KANTOKU_SUMMARY: fixed.txt を足した"
else
  touch fixed2.txt
  echo call >> "${T}/calls"
  echo "KANTOKU_SUMMARY: fixed2.txt を足した"
fi
DOC

# ---- 偽の強いモデル（script-keep-mark の s1-c1 と同じ。FAKE_MODE=good で使う）
cat > "${T}/fake-strong.sh" <<'EOF'
#!/bin/sh
prompt=$(cat)
dir="$(dirname "$0")/prompts"
mkdir -p "$dir"
n=$(ls "$dir" | wc -l | tr -d ' ')
n=$((n + 1))
printf '%s\n' "$prompt" > "$dir/$(printf '%04d' "$n").txt"
case "$prompt" in
  *KANTOKU_VERIFY_RESULT*)
    draft=$(printf '%s\n' "$prompt" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
    mkdir -p "$(dirname "$draft")"
    body='set -euo pipefail; echo ok'
    { echo '#!/usr/bin/env bash'
      printf '%s\n' "$prompt" | grep -E '^# (daihon-check|def-hash):' | head -n 2
      printf '%s\n' "$body"; } > "$draft"
    echo 'KANTOKU_VERIFY_RESULT: passed'
    echo 'KANTOKU_VERIFY_SUMMARY: fake: wrote a script' ;;
  *)
    echo 'KANTOKU_SUMMARY: fake: changed nothing' ;;
esac
EOF

# ---- s2-c3 のスクリプトを置かせ、記録だけ除いて commit
FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" kantoku watch --once --scenario session-handoff --ignore-dependencies > "${T}/watch1.out" 2>&1
[ -f daihon/state/scripts/session-handoff/s2-c3.sh ] || { echo "NG: 準備の kantoku watch --once --scenario session-handoff --ignore-dependencies で s2-c3 の再実行用スクリプトが置かれない: $(first_line "${T}/watch1.out")"; exit 1; }
jq 'del(.checks["s2-c3"])' daihon/state/scenarios/session-handoff.json > "${T}/sh3.json" && cp "${T}/sh3.json" daihon/state/scenarios/session-handoff.json \
  && git add daihon && git commit -qm placed || { echo "NG: placed の commit ができない"; exit 1; }

# ---- 1 回目: デーモンが自分で dev に入れる（merged）まで待つ
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"
kantoku auto-fix --enable --worker "cmd:sh ${T}/two.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi
i=0
oc1=""
while [ "${i}" -lt 60 ]; do
  oc1="$(st_json | jq -r '.auto_fix.repos[0].last.outcome // empty' 2>/dev/null)"
  [ "${oc1}" = "merged" ] && break
  sleep 1
  i=$((i + 1))
done
st_json > "${T}/st1.json"
kantoku daemon stop >/dev/null 2>&1
if [ "${oc1}" != "merged" ]; then
  echo "NG: 1 回目の .auto_fix.repos[0].last.outcome が 60 秒のうちに merged にならない（${oc1:-なし}: $(jq -c '.auto_fix.repos[0].last' "${T}/st1.json" 2>/dev/null | head -c 300)）"
  exit 1
fi

# ---- 2 回目の準備: s2-c4・s2-c5 を足して置かせ、s2-c5 の記録だけ落ちたものに書き換え（s2-c4 は通ったまま）、
#      順番待ちを s1-c1 と同じ形で checks だけ ["s2-c5"] にして commit
printf '%s\n' '- [auto] s2-c4: 空の SAMPLE_CLI_HOME で sample-cli init beta を実行する → 終了コード 0 で終わる' \
  '- [auto] s2-c5: 空の SAMPLE_CLI_HOME で sample-cli init gamma を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-handoff.md
SAMPLE_CLI_FULL=1 FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" kantoku watch --once --scenario session-handoff --ignore-dependencies > "${T}/watch2.out" 2>&1
for c in s2-c4 s2-c5; do
  [ -f "daihon/state/scripts/session-handoff/${c}.sh" ] || { echo "NG: 準備の kantoku watch --once --scenario session-handoff --ignore-dependencies で ${c} の再実行用スクリプトが置かれない: $(first_line "${T}/watch2.out")"; exit 1; }
done
s4="$(jq -r '.checks["s2-c4"].result.state // empty' daihon/state/scenarios/session-handoff.json 2>/dev/null)"
[ "${s4}" = "passed" ] || { echo "NG: 準備の見張りのあと、s2-c4 が「通った」になっていない（${s4:-記録なし}）"; exit 1; }
jq '.checks["s2-c5"].result |= (.state = "failed" | .evidence.summary = "準備で落ちたことにした")' daihon/state/scenarios/session-handoff.json > "${T}/sh5.json" && cp "${T}/sh5.json" daihon/state/scenarios/session-handoff.json \
  && printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c5"],"at":"2026-12-09T00:00:00+09:00"}]}' > daihon/state/fix-queue.json \
  && git add daihon && git commit -qm second || { echo "NG: second の commit ができない"; exit 1; }

if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start2.out" 2>&1; then
  echo "NG: 2 回目の kantoku daemon start が失敗した: $(tail -n 3 "${T}/start2.out" | tr '\n' ' ')"
  exit 1
fi
# calls が 2 行になり、さらに decisions の長さが 1 になるまで最大 60 秒待つ
# （2 回目の回が判断待ちにならずに終わり、デーモンが手すきで順番待ちも空のときは、そこで待つのをやめる）
prev_at="$(jq -r '.auto_fix.repos[0].last.at // empty' "${T}/st1.json" 2>/dev/null)"
i=0
while [ "${i}" -lt 60 ]; do
  nc="$(wc -l < "${T}/calls" 2>/dev/null | tr -d ' ')"
  cur="$(st_json)"
  nd="$(printf '%s' "${cur}" | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
  [ "${nc}" = "2" ] && [ "${nd}" = "1" ] && break
  at="$(printf '%s' "${cur}" | jq -r '.auto_fix.repos[0].last.at // empty' 2>/dev/null)"
  oc="$(printf '%s' "${cur}" | jq -r '.auto_fix.repos[0].last.outcome // empty' 2>/dev/null)"
  stt="$(printf '%s' "${cur}" | jq -r '.auto_fix.repos[0].state // empty' 2>/dev/null)"
  if [ -n "${at}" ] && [ "${at}" != "${prev_at}" ] && [ "${oc}" != "decision" ] && [ "${stt}" = "idle" ] && [ ! -s daihon/state/fix-queue.json ]; then
    break
  fi
  sleep 1
  i=$((i + 1))
done
sleep 3
st_json > "${T}/st2.json"
kantoku daemon stop >/dev/null 2>&1

# ---- 期待
nd2="$(jq -r '(.auto_fix.repos[0].decisions // []) | length' "${T}/st2.json" 2>/dev/null)"
if [ "${nd2}" != "1" ]; then
  echo "NG: st2.json の .auto_fix.repos[0].decisions の長さが 1 でない（${nd2:-不明}、calls は $(wc -l < "${T}/calls" 2>/dev/null | tr -d ' ') 行、last: $(jq -c '.auto_fix.repos[0].last' "${T}/st2.json" 2>/dev/null | head -c 300)）"
  exit 1
fi
F="$(jq -r '.auto_fix.repos[0].decisions[0].finding // empty' "${T}/st2.json" 2>/dev/null)"
FF="daihon/state/findings/${F}.json"
if [ -z "${F}" ] || [ ! -f "${FF}" ]; then
  echo "NG: 判断待ちの finding の発見ファイルが無い（${F:-finding なし}）"
  exit 1
fi
jq -r '(.summary // "") + "\n" + (.detail // "")' "${FF}" > "${T}/text.txt" 2>/dev/null
P='今回足した・変えたチェックのうち着手前から通っていたもの'
grep -F "${P}" "${T}/text.txt" | grep -F 's2-c4' > "${T}/lines.txt"
if [ ! -s "${T}/lines.txt" ]; then
  echo "NG: 発見 ${F} の summary と detail に「${P}」と s2-c4 を含む行が無い: $(grep -F "${P}" "${T}/text.txt" | head -n 1 | head -c 300)"
  exit 1
fi
if grep -qE 's2-c3|s2-c5' "${T}/lines.txt"; then
  echo "NG: 発見 ${F} の「${P}」と s2-c4 を含む行に s2-c3 か s2-c5 がある: $(grep -E 's2-c3|s2-c5' "${T}/lines.txt" | head -n 1 | head -c 300)"
  exit 1
fi
echo "OK: 2 回目の判断待ちは 1 つで、発見 ${F} の「${P}」の行に s2-c4 があり、s2-c3 も s2-c5 も無い"
exit 0
