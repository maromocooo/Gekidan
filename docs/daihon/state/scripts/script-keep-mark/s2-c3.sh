#!/usr/bin/env bash
# daihon-check: script-keep-mark/s2-c3
# def-hash: sha256:dca998f29be46317d58825beff1b1e73f6ba113f9480595ee431104ea8564ac8
# 置いてある再実行用スクリプトが目印を外す書き方だったとき、強いモデルが使える見張りが、
# それを走らせずに強いモデルに作り直させ、作り直したスクリプトで s2-c2 を passed にするかを確かめる。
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

# --- 2 回目: 強いモデルが使える見張り
rm -rf "${T}/prompts"
FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force --json > "${D}/out4.json" 2> "${D}/err4.txt"
echo "2 回目の kantoku watch exit=$?"
ran="$(ls "${D}/ran")"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: ls の出力は空
if [ -n "${ran}" ]; then
  fail "ls の出力が空ではない（$(printf '%s' "${ran}" | tr '\n' ' ')）"
fi

# --- 期待 2: チェック s2-c2: を含むプロンプトが 1 つ以上あり、そのどれかに
#     目印を外す行（UNSET_LINE）と、DAIHON_AGENT と 77 をどちらも含む決まりの行がある
np=0
found=0
if [ -d "${T}/prompts" ]; then
  while IFS= read -r p; do
    [ -n "${p}" ] || continue
    np=$((np + 1))
    if grep -qF "${UNSET_LINE}" "${p}" && grep 'DAIHON_AGENT' "${p}" | grep -q '77'; then
      found=1
    fi
  done < <(grep -l 'チェック s2-c2:' "${T}/prompts"/* 2>/dev/null | sort)
fi
echo "s2-c2 のプロンプトの数=${np}"
if [ "${np}" -lt 1 ]; then
  fail "チェック s2-c2: を含むプロンプトが無い"
elif [ "${found}" -ne 1 ]; then
  fail "s2-c2 のプロンプトのどれにも、目印を外す行と、DAIHON_AGENT と 77 をどちらも含む決まりの行の両方が無い"
fi

# --- 期待 3: s2-c2 が passed
st2="$(jq -r '.checks["s2-c2"].result.state // empty' "${STATE}" 2>/dev/null)"
echo "s2-c2 記録=${st2}"
if [ "${st2}" != "passed" ]; then
  fail "s2-c2 が passed ではない（記録: ${st2:-なし}）"
fi

# --- 期待 4: 置かれた s2-c2.sh に unset が無い
if [ ! -f "${F}" ]; then
  fail "${F} が無い"
elif grep -q "un""set" "${F}"; then
  fail "s2-c2.sh に目印を外す行が残っている: $(grep -n "un""set" "${F}" | head -n 1)"
fi

if [ "${ok}" -ne 1 ]; then
  { echo "--- out4.json"; head -c 4000 "${D}/out4.json"; echo; echo "--- err4.txt"; tail -n 20 "${D}/err4.txt"; } >&2
  exit 1
fi
echo "通った: 置いてあった目印を外すスクリプトは走らず、強いモデルに引っかかった行と決まりを添えて作り直させ、s2-c2 は passed で、置かれたスクリプトに目印を外す行が無い"
exit 0
