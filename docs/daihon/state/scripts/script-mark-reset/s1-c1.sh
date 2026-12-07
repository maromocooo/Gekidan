#!/usr/bin/env bash
# daihon-check: script-mark-reset/s1-c1
# def-hash: sha256:241a2e92da9f9d866085175356d457789e4f417e0ce6034728bd1da1efcee9d7
# 置いてある再実行用スクリプトが目印や中から呼ばれた印を外す書き方で、記録が passed のとき、
# --no-model の見張りがそれを走らせずに記録を検証待ち（pending）に戻し、前の passed を履歴に残すかを確かめる。
# 2 回回しても戻した記録が増えないこと、形式チェックが通ることも見る。
# 外す書き方の文字列は、このスクリプト自身が検査に引っかからないよう、分けてつないで作る。

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku daihon jq git; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからない"; exit 77
  fi
done

ROOT="$(pwd)"
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "Daihon/examples の見本が無い"; exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
T="${D}/tools"
mkdir -p "${T}" "${D}/ran"

# 外す書き方（分けてつなぐ）
U="un""set"
AG="DAIHON_""AGENT"
IR="GEKIDAN_""INSIDE_RUN"

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ作り。ここでは good だけ使う）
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

IDS="s2-c2 s2-c3 s2-c4"
OFF_IDS="s2-c2 s2-c3"

# --- 見本の写しを作り、s2-c2 から s2-c4 を足す
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
i=1
for w in 赤 青 黄; do
  i=$((i + 1))
  printf '%s\n' "- [auto] s2-c${i}: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する ${w} → 終了コード 0 で終わる ${w}" >> daihon/scenarios/session-start.md
done
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

# --- 1 回目: FAKE_MODE=good で 3 個を passed にする
FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force --json > "${D}/out.json" 2> "${D}/err.txt"
echo "1 回目の kantoku watch exit=$?"

STATE="daihon/state/scenarios/session-start.json"
SD="daihon/state/scripts/session-start"
for id in ${IDS}; do
  st="$(jq -r --arg id "${id}" '.checks[$id].result.state // empty' "${STATE}" 2>/dev/null)"
  if [ "${st}" != "passed" ] || [ ! -f "${SD}/${id}.sh" ]; then
    echo "NG: 準備の見張りで ${id} が passed にならない（記録: ${st:-なし}）"
    exit 1
  fi
done

# --- 置いてある 3 個のスクリプトの本文を置き換える（先頭 3 行は残す）
for id in ${IDS}; do
  case "${id}" in
    s2-c2) line="${U} ${AG}" ;;
    s2-c3) line="${U} ${IR}" ;;
    s2-c4) line="${AG}=outer-test true" ;;
  esac
  f="${SD}/${id}.sh"
  head -n 3 "${f}" > "${f}.new"
  printf '%s\n' "${line}" "touch \"${D}/ran/${id}\"" "echo ok" >> "${f}.new"
  mv "${f}.new" "${f}"
done

# --- 2 回目: --no-model で走らせる
PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --no-model --force --json > "${D}/out2.json" 2> "${D}/err2.txt"
echo "2 回目の kantoku watch exit=$?"
ran="$(ls "${D}/ran")"
echo "ran: $(printf '%s' "${ran}" | tr '\n' ' ')"
cp "${STATE}" "${D}/st1.json"

# --- 3 回目: 同じ見張りをもう 1 回
PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --no-model --force --json > "${D}/out3.json" 2> "${D}/err3.txt"
echo "3 回目の kantoku watch exit=$?"
cp "${STATE}" "${D}/st2.json"

daihon validate > "${D}/validate.txt" 2>&1
vcode=$?
echo "exit=${vcode}"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: ls に出るのは s2-c4 だけ
if [ "$(printf '%s\n' "${ran}" | sed '/^$/d' | tr '\n' ' ')" != "s2-c4 " ]; then
  fail "ls に出たのが s2-c4 だけではない（$(printf '%s' "${ran}" | tr '\n' ' ')）"
fi

# --- 期待 2: st1.json で s2-c2 と s2-c3 は pending、summary に「外す」、history の最後は passed
for id in ${OFF_IDS}; do
  st="$(jq -r --arg id "${id}" '.checks[$id].result.state // empty' "${D}/st1.json" 2>/dev/null)"
  sm="$(jq -r --arg id "${id}" '.checks[$id].result.evidence.summary // empty' "${D}/st1.json" 2>/dev/null)"
  hl="$(jq -r --arg id "${id}" '(.checks[$id].history // []) | last | .state? // empty' "${D}/st1.json" 2>/dev/null)"
  echo "${id}: state=${st:-なし} summary=${sm:-なし} history の最後=${hl:-なし}"
  [ "${st}" = "pending" ] || fail "st1.json の ${id} の result.state が pending ではない（${st:-なし}）"
  printf '%s' "${sm}" | grep -q '外す' || fail "st1.json の ${id} の result.evidence.summary に「外す」が無い（${sm:-なし}）"
  [ "${hl}" = "passed" ] || fail "st1.json の ${id} の history の最後の要素の state が passed ではない（${hl:-なし}）"
done

# --- 期待 3: s2-c4 は passed
st4="$(jq -r '.checks["s2-c4"].result.state // empty' "${D}/st1.json" 2>/dev/null)"
[ "${st4}" = "passed" ] || fail "st1.json の s2-c4 の result.state が passed ではない（${st4:-なし}）"

# --- 期待 4: out2.json の needs_model に s2-c2 と s2-c3、out2.json に「検証待ち」
nm="$(jq -c '[ (.. | objects | .needs_model? // empty | if type == "array" then .[] else empty end
                | if type == "object" then (.check // .id // .check_id // "") else . end),
              (.. | objects | select(.result? == "needs_model") | .check? // empty) ]
             | map(tostring | sub("^.*/"; "")) | unique' "${D}/out2.json" 2>/dev/null)"
[ -n "${nm}" ] || nm="[]"
echo "needs_model: ${nm}"
for id in ${OFF_IDS}; do
  if ! printf '%s' "${nm}" | jq -e --arg id "${id}" 'any(.[]; . == $id)' >/dev/null 2>&1; then
    fail "out2.json の needs_model に ${id} が無い"
  fi
done
grep -q '検証待ち' "${D}/out2.json" || fail "out2.json に「検証待ち」が無い"

# --- 期待 5: st2.json の s2-c2 と s2-c3 の result と history の数が st1.json と同じ
for id in ${OFF_IDS}; do
  r1="$(jq -cS --arg id "${id}" '.checks[$id].result' "${D}/st1.json" 2>/dev/null)"
  r2="$(jq -cS --arg id "${id}" '.checks[$id].result' "${D}/st2.json" 2>/dev/null)"
  h1="$(jq -r --arg id "${id}" '(.checks[$id].history // []) | length' "${D}/st1.json" 2>/dev/null)"
  h2="$(jq -r --arg id "${id}" '(.checks[$id].history // []) | length' "${D}/st2.json" 2>/dev/null)"
  [ "${r1}" = "${r2}" ] || fail "st2.json の ${id} の result が st1.json と違う"
  [ "${h1}" = "${h2}" ] || fail "st2.json の ${id} の history の数が st1.json と違う（${h1} → ${h2}）"
done

# --- 期待 6: daihon validate は exit=0
[ "${vcode}" -eq 0 ] || fail "daihon validate が exit=${vcode}: $(head -n 3 "${D}/validate.txt" | tr '\n' ' ')"

if [ "${ok}" -ne 1 ]; then
  { echo "--- out2.json"; head -c 4000 "${D}/out2.json"; echo; echo "--- err2.txt"; tail -n 20 "${D}/err2.txt"; } >&2
  exit 1
fi
echo "通った: 印を外す 2 個は走らず検証待ちに戻り（理由と履歴つき、needs_model に入る）、2 回目も変わらず、s2-c4 だけ走って passed、validate は 0"
exit 0
