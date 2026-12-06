#!/usr/bin/env bash
# daihon-check: script-keep-mark/s2-c2
# def-hash: sha256:2fd3e3365bed94018f9eec3f4a13a48a7f07785bd7ea73c50a2d303b48b5482e
# 置いてある再実行用スクリプトが目印を外す書き方だったとき、目印の付いた所から打った
# 記録を変えずに走らせる口（--no-model --no-record）が、それを走らせずに理由つきで出すかを確かめる。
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
UNSET_LINE="un""set DAIHON_AGENT"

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

# --- 見本の写しを作り、s2-c2 を足す（s1-c1 と同じ準備）
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md \
  && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

# --- 1 回目: FAKE_MODE=good で s2-c2 を passed にする
FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force --json > "${D}/out.json" 2> "${D}/err.txt"
echo "1 回目の kantoku watch exit=$?"

STATE="daihon/state/scenarios/session-start.json"
F="daihon/state/scripts/session-start/s2-c2.sh"
st="$(jq -r '.checks["s2-c2"].result.state // empty' "${STATE}" 2>/dev/null)"
if [ "${st}" != "passed" ] || [ ! -f "${F}" ]; then
  echo "NG: 準備の見張りで s2-c2 が passed にならない（記録: ${st:-なし}）"
  exit 1
fi

# --- s2-c2.sh の先頭 3 行を残して、本文を置き換える
head -n 3 "${F}" > "${F}.new"
printf '%s\n' "${UNSET_LINE}" "touch \"${D}/ran/s2-c2\"" "echo ok" >> "${F}.new"
mv "${F}.new" "${F}"

# --- 2 回目: 目印の付いた所から、記録を変えずに走らせる口を打つ
DAIHON_AGENT=outer-test PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --no-model --no-record > "${D}/out3.txt" 2> "${D}/err3.txt"
echo "2 回目の kantoku watch exit=$?"
ran="$(ls "${D}/ran")"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: ls の出力は空
if [ -n "${ran}" ]; then
  fail "ls の出力が空ではない（$(printf '%s' "${ran}" | tr '\n' ' ')）"
fi

# --- 期待 2: out3.txt で s2-c2 が走らせられないと出て、理由に目印を外す書き方と unset DAIHON_AGENT がある
# s2-c2 が出た行から、次のチェックの id が出る行の手前までを、s2-c2 の分として見る
block="$(awk '
  /(^|[^0-9A-Za-z-])s2-c2([^0-9]|$)/ { inb = 1; print; next }
  inb && /(^|[^0-9A-Za-z-])s[0-9]+-c[0-9]+([^0-9]|$)/ { inb = 0 }
  inb { print }
' "${D}/out3.txt")"
if [ -z "${block}" ]; then
  fail "out3.txt に s2-c2 が出ていない"
else
  if ! printf '%s\n' "${block}" | grep -Eq '走らせられない|走らせていない|走らせなかった|走らせません|走らせない'; then
    fail "out3.txt に、s2-c2 が走らせられないと出ていない"
  fi
  if ! printf '%s\n' "${block}" | grep -q '目印' || ! printf '%s\n' "${block}" | grep -q '外す'; then
    fail "out3.txt の s2-c2 の理由に、目印を外す書き方であることが無い"
  fi
  if ! printf '%s\n' "${block}" | grep -qF "${UNSET_LINE}"; then
    fail "out3.txt の s2-c2 の理由に、引っかかった行（目印を外す行）が無い"
  fi
fi

if [ "${ok}" -ne 1 ]; then
  { echo "--- out3.txt"; head -c 4000 "${D}/out3.txt"; echo; echo "--- err3.txt"; tail -n 20 "${D}/err3.txt"; } >&2
  exit 1
fi
echo "通った: 目印の付いた --no-record の口で s2-c2 は走らず、目印を外す書き方なので走らせられないと、引っかかった行つきで出た"
exit 0
