#!/usr/bin/env bash
# daihon-check: script-keep-inside-mark/s1-c1
# def-hash: sha256:c80fe327d3d0909fc894dd90ff8d5ccacfaef2dd0714665b929396aeffca21f9
# 偽の強いモデルが 1 回目に中から呼ばれた印を外す書き方の下書きを返したとき、見張りがそれを置かずに書き直させ、
# 書き直した下書きで s2-c2 が passed になるかを確かめる（script-keep-mark の s1-c1 と同じ作り）。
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
mkdir -p "${T}"

# 中から呼ばれた印を外す書き方（分けてつなぐ）
UNSET_LINE="un""set GEKIDAN_INSIDE_RUN"

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ作りに unset-inside を足す）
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
    ui="un""set GEKIDAN_INSIDE_RUN"
    case "${FAKE_MODE:-good}" in
      unset)
        if [ "$k" -le 1 ]; then body="set -euo pipefail; ${u}; echo ok"; else body='set -euo pipefail; echo ok'; fi ;;
      unset-inside)
        if [ "$k" -le 1 ]; then body="set -euo pipefail; ${ui}; echo ok"; else body='set -euo pipefail; echo ok'; fi ;;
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

# --- 見本の写しを作り、s2-c2 を足す
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md \
  && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

FAKE_MODE=unset-inside KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "kantoku watch exit=${code}"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: s2-c2 が passed
state="$(jq -r '.checks["s2-c2"].result.state // empty' daihon/state/scenarios/session-start.json 2>/dev/null)"
json_res="$(jq -r '[.. | objects | select(.check? == "s2-c2") | .result? // empty] | first // empty' "${D}/out.json" 2>/dev/null)"
echo "s2-c2 記録=${state} 出力=${json_res}"
if [ "${state}" != "passed" ] && [ "${json_res}" != "passed" ]; then
  fail "s2-c2 が passed になっていない（記録: ${state:-なし}、出力: ${json_res:-なし}）"
fi

# --- 期待 2: チェック s2-c2: を含むプロンプトがちょうど 2 つ
prompts=()
if [ -d "${T}/prompts" ]; then
  while IFS= read -r f; do
    [ -n "${f}" ] && prompts+=("${f}")
  done < <(grep -l 'チェック s2-c2:' "${T}/prompts"/* 2>/dev/null | sort)
fi
np="${#prompts[@]}"
echo "s2-c2 のプロンプトの数=${np}"
if [ "${np}" -ne 2 ]; then
  fail "チェック s2-c2: を含むプロンプトがちょうど 2 つではない（${np} 個）"
fi

# --- 期待 3: 1 つ目に GEKIDAN_INSIDE_RUN と 77 をどちらも含む決まりの行
if [ "${np}" -ge 1 ]; then
  if ! grep 'GEKIDAN_INSIDE_RUN' "${prompts[0]}" | grep -q '77'; then
    fail "1 つ目の s2-c2 のプロンプトに、GEKIDAN_INSIDE_RUN と 77 をどちらも含む決まりの行が無い"
  fi
fi

# --- 期待 4: 2 つ目に引っかかった行（中から呼ばれた印を外す行）
if [ "${np}" -ge 2 ]; then
  if ! grep -qF "${UNSET_LINE}" "${prompts[1]}"; then
    fail "2 つ目の s2-c2 のプロンプトに、引っかかった行（中から呼ばれた印を外す行）が無い"
  fi
fi

# --- 期待 5: 置かれた s2-c2.sh に unset が無い
placed="daihon/state/scripts/session-start/s2-c2.sh"
if [ ! -f "${placed}" ]; then
  fail "${placed} が置かれていない"
elif grep -q "un""set" "${placed}"; then
  fail "置かれた s2-c2.sh に外す行が残っている: $(grep -n "un""set" "${placed}" | head -n 1)"
fi

if [ "${ok}" -ne 1 ]; then
  exit 1
fi
echo "通った: s2-c2 は中から呼ばれた印を外す書き方で書き直されたあと passed、プロンプトは 2 つで決まりの行と引っかかった行があり、置かれたスクリプトに外す行が無い"
exit 0
