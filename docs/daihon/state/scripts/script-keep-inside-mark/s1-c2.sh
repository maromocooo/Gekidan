#!/usr/bin/env bash
# daihon-check: script-keep-inside-mark/s1-c2
# def-hash: sha256:676e200e4934d9ff7514b9f4c1ec2217036e5f48ac04ba274f2a9b3735a0db82
# 置いてある再実行用スクリプトが「中から呼ばれた印」GEKIDAN_INSIDE_RUN を外す書き方だったとき、
# --no-model の見張りがそれを走らせずに needs_model に数え、製品の落ち（failed）として記録しないかを確かめる。
# 空でない値を付ける書き方と調べるだけの書き方は走る。
# 外す書き方の文字列は、このスクリプト自身が検査に引っかからないよう、分けてつないで作る。

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku jq git; do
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
EU="env -""u"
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

IDS="s2-c2 s2-c3 s2-c4 s2-c5 s2-c6"
OFF_IDS="s2-c2 s2-c3 s2-c4"

# --- 見本の写しを作り、s2-c2 から s2-c6 を足す
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
i=1
for w in 赤 青 黄 緑 白; do
  i=$((i + 1))
  printf '%s\n' "- [auto] s2-c${i}: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する ${w} → 終了コード 0 で終わる ${w}" >> daihon/scenarios/session-start.md
done
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

# --- 1 回目: FAKE_MODE=good で 5 個を passed にする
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

# --- 置いてある 5 個のスクリプトの本文を置き換える（見出しの 3 行は残す）
for id in ${IDS}; do
  case "${id}" in
    s2-c2) line="${U} ${IR}" ;;
    s2-c3) line="${EU} ${IR} true" ;;
    s2-c4) line="${IR}= true" ;;
    s2-c5) line="${IR}=kantoku-fix true" ;;
    s2-c6) line="[ -n \"\${${IR}:-}\" ] || true" ;;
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

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: ls に出るのは s2-c5 と s2-c6 の 2 つだけ
if [ "$(printf '%s\n' "${ran}" | sort | tr '\n' ' ')" != "s2-c5 s2-c6 " ]; then
  fail "ls に出たのが s2-c5 と s2-c6 の 2 つだけではない（$(printf '%s' "${ran}" | tr '\n' ' ')）"
fi

# --- 期待 2: needs_model に s2-c2・s2-c3・s2-c4 がどれもあり、s2-c5 と s2-c6 は無い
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
for id in s2-c5 s2-c6; do
  if printf '%s' "${nm}" | jq -e --arg id "${id}" 'any(.[]; . == $id)' >/dev/null 2>&1; then
    fail "out2.json の needs_model に ${id} がある"
  fi
done

# --- 期待 3: s2-c2 から s2-c4 の記録の state は、どれも failed ではない
for id in ${OFF_IDS}; do
  st="$(jq -r --arg id "${id}" '.checks[$id].result.state // empty' "${STATE}" 2>/dev/null)"
  echo "${id} の記録の state: ${st:-なし}"
  if [ "${st}" = "failed" ]; then
    fail "${id} の記録の state が failed になった（製品の落ちとして記録された）"
  fi
done

if [ "${ok}" -ne 1 ]; then
  { echo "--- out2.json"; head -c 4000 "${D}/out2.json"; echo; echo "--- err2.txt"; tail -n 20 "${D}/err2.txt"; } >&2
  exit 1
fi
echo "通った: 印を外す 3 個は走らず needs_model に入り記録は failed にならず、s2-c5 と s2-c6 だけ走った"
exit 0
