#!/usr/bin/env bash
# daihon-check: script-keep-mark/s2-c1
# def-hash: sha256:cde385e4da7791ec109b69541c48d5f0b17bc7e616a388460605b8d5733e1001
# 置いてある再実行用スクリプトが目印を外す書き方だったとき、--no-model の見張りがそれを走らせずに
# needs_model に数え、製品の落ち（failed）として記録しないかを確かめる。空でない値を付ける書き方と調べるだけの書き方は走る。
# 目印を外す書き方の文字列は、このスクリプト自身が検査に引っかからないよう、分けてつないで作る。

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

# 目印を外す書き方（分けてつなぐ）
U="un""set"
EU="env -""u"
EI="env -""i"
AG="DAIHON_AGENT"

# --- 偽の強いモデル（s1-c1 と同じ）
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
    id=$(printf '%s\n' "$prompt" | sed -n 's/^チェック \([^:]*\):.*/\1/p' | head -n 1)
    k=$(grep -l "^チェック ${id}:" "$dir"/* 2>/dev/null | wc -l | tr -d ' ')
    draft=$(printf '%s\n' "$prompt" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
    mkdir -p "$(dirname "$draft")"
    u="un""set DAIHON_AGENT"
    case "${FAKE_MODE:-good}" in
      unset)
        if [ "$k" -le 1 ]; then body="set -euo pipefail; ${u}; echo ok"; else body='set -euo pipefail; echo ok'; fi ;;
      outer)
        body='set -euo pipefail; DAIHON_AGENT=outer-test true; [ -n "${DAIHON_AGENT:-}" ] || true; echo ok' ;;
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

IDS="s2-c2 s2-c3 s2-c4 s2-c5 s2-c6 s2-c7 s2-c8 s2-c9 s2-c10"
OFF_IDS="s2-c2 s2-c3 s2-c4 s2-c5 s2-c6 s2-c7 s2-c8"

# --- 見本の写しを作り、s2-c2 から s2-c10 を足す
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
i=1
for w in 赤 青 黄 緑 白 黒 紫 茶 灰; do
  i=$((i + 1))
  printf '%s\n' "- [auto] s2-c${i}: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する ${w} → 終了コード 0 で終わる ${w}" >> daihon/scenarios/session-start.md
done
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

# --- 1 回目: FAKE_MODE=good で 9 個を passed にする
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
  jq -r --arg id "${id}" '.checks[$id].result.at // empty' "${STATE}" > "${D}/at-${id}.txt"
done

# --- 置いてある 9 個のスクリプトの本文を置き換える（先頭 3 行は残す）
for id in ${IDS}; do
  case "${id}" in
    s2-c2) line="${U} ${AG}" ;;
    s2-c3) line="${EU} ${AG} true" ;;
    s2-c4) line="${AG}= true" ;;
    s2-c5) line="${AG}=\"\" true" ;;
    s2-c6) line="${AG}='' true" ;;
    s2-c7) line="export ${AG}=" ;;
    s2-c8) line="${EI} PATH=\"\${PATH}\" true" ;;
    s2-c9) line="${AG}=outer-test true" ;;
    s2-c10) line="[ -n \"\${${AG}:-}\" ] || true" ;;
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

# --- 期待 1: ls に出るのは s2-c10 と s2-c9 の 2 つだけ
if [ "$(printf '%s\n' "${ran}" | sort | tr '\n' ' ')" != "s2-c10 s2-c9 " ]; then
  fail "ls に出たのが s2-c10 と s2-c9 の 2 つだけではない（$(printf '%s' "${ran}" | tr '\n' ' ')）"
fi

# --- 期待 2: needs_model に s2-c2 から s2-c8 がどれもあり、s2-c9 と s2-c10 は無い
# トップ（など）の needs_model の並びと、結果が needs_model のチェックのどちらでも数える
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
for id in s2-c9 s2-c10; do
  if printf '%s' "${nm}" | jq -e --arg id "${id}" 'any(.[]; . == $id)' >/dev/null 2>&1; then
    fail "out2.json の needs_model に ${id} がある"
  fi
done

# --- 期待 3: s2-c2 から s2-c8 のそれぞれについて、目印を外す書き方なので走らせなかったことが出る
for id in ${OFF_IDS}; do
  # そのチェックの記録（オブジェクト）か、そのチェックの id を含む出力の行
  objs="$(jq -c --arg id "${id}" '[.. | objects | select(((.check? // .id? // "") | tostring | sub("^.*/"; "")) == $id)]' "${D}/out2.json" 2>/dev/null)"
  lines="$(jq -r '.. | strings' "${D}/out2.json" 2>/dev/null | grep -E "(^|[^0-9A-Za-z-])${id}([^0-9]|\$)")"
  found=0
  for t in "${objs}" "${lines}"; do
    if printf '%s' "${t}" | grep -Eq '目印|DAIHON_AGENT' && printf '%s' "${t}" | grep -Eq '走らせ|走ら|実行し'; then
      found=1
    fi
  done
  if [ "${found}" -ne 1 ]; then
    fail "out2.json に、${id} を目印を外す書き方なので走らせなかったことが出ていない"
  fi
done

# --- 期待 4: s2-c2 から s2-c8 の記録の state は、どれも failed ではない
for id in ${OFF_IDS}; do
  st="$(jq -r --arg id "${id}" '.checks[$id].result.state // empty' "${STATE}" 2>/dev/null)"
  echo "${id} の記録の state: ${st:-なし}（1 回目の at: $(cat "${D}/at-${id}.txt")）"
  if [ "${st}" = "failed" ]; then
    fail "${id} の記録の state が failed になった（製品の落ちとして記録された）"
  fi
done

if [ "${ok}" -ne 1 ]; then
  { echo "--- out2.json"; head -c 6000 "${D}/out2.json"; echo; echo "--- err2.txt"; tail -n 20 "${D}/err2.txt"; } >&2
  exit 1
fi
echo "通った: 目印を外す 7 個は走らず needs_model に入り理由が出て、記録は failed にならず、s2-c9 と s2-c10 だけ走った"
exit 0
