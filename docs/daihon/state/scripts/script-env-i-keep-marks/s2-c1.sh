#!/usr/bin/env bash
# daihon-check: script-env-i-keep-marks/s2-c1
# def-hash: sha256:d146649e94a715029e3d0fcfa5958d0dc0bae5debc1886fd9e1b86ac75d24b8d
# 偽の強いモデルが、2 つの印を両方渡して環境を空にする書き方の下書きを返したとき、
# 見張りが書き直しを頼まずにそのまま置き、s2-c2 が passed になるかと、
# 強いモデルへの頼みに env -i の形・perl と exec -c の禁止・77 の決まりがあるかを確かめる。
# 環境を空にする書き方と印を渡す文字列は、このスクリプト自身が検査に引っかからないよう、分けてつないで作る。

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

# 探す文字列（分けてつなぐ）
EI="env -""i"
AG="DAIHON""_AGENT"
IR="GEKIDAN""_INSIDE_RUN"
DL='$'
AGV="${AG}=\"${DL}{${AG}-}\""
IRV="${IR}=\"${DL}{${IR}-}\""
OLD="空の値・\`${EI}\` を書かない"

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ作りに FAKE_MODE=envi を足したもの）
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
    e="env -""i"
    a="DAIHON""_AGENT"
    g="GEKIDAN""_INSIDE_RUN"
    s='$'
    case "${FAKE_MODE:-good}" in
      unset)
        if [ "$k" -le 1 ]; then body="set -euo pipefail; ${u}; echo ok"; else body='set -euo pipefail; echo ok'; fi ;;
      outer)
        body='set -euo pipefail; DAIHON_AGENT=outer-test true; [ -n "${DAIHON_AGENT:-}" ] || true; echo ok' ;;
      envi)
        body="set -euo pipefail; ${e} PATH=\"${s}{PATH}\" ${a}=\"${s}{${a}-}\" ${g}=\"${s}{${g}-}\" true; echo ok" ;;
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

FAKE_MODE=envi KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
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

# --- 期待 2: チェック s2-c2: を含むプロンプトがちょうど 1 つ（書き直しは頼まれていない）
np=0
prompt_file=""
if [ -d "${T}/prompts" ]; then
  np="$(grep -l 'チェック s2-c2:' "${T}/prompts"/* 2>/dev/null | wc -l | tr -d ' ')"
  prompt_file="$(grep -l 'チェック s2-c2:' "${T}/prompts"/* 2>/dev/null | head -n 1)"
fi
echo "s2-c2 のプロンプトの数=${np}"
if [ "${np}" -ne 1 ]; then
  fail "チェック s2-c2: を含むプロンプトがちょうど 1 つではない（${np} 個）"
fi

# --- 期待 3: 置かれた s2-c2.sh に env -i と GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}" がある
placed="daihon/state/scripts/session-start/s2-c2.sh"
if [ ! -f "${placed}" ]; then
  fail "${placed} が置かれていない"
else
  if ! grep -qF -- "${EI}" "${placed}"; then
    fail "置かれた s2-c2.sh に ${EI} が無い"
  fi
  if ! grep -qF -- "${IRV}" "${placed}"; then
    fail "置かれた s2-c2.sh に ${IRV} が無い"
  fi
fi

# --- 期待 4: そのプロンプトの中身
if [ -n "${prompt_file}" ] && [ -f "${prompt_file}" ]; then
  if ! grep -F -- "${EI}" "${prompt_file}" | grep -F -- "${AGV}" | grep -qF -- "${IRV}"; then
    fail "プロンプトに ${EI} と ${AGV} と ${IRV} をどれも含む行が無い"
  fi
  if ! grep -F 'perl' "${prompt_file}" | grep -qF 'exec -c'; then
    fail "プロンプトに perl と exec -c をどちらも含む行が無い"
  fi
  if ! grep -F -- "${AG}" "${prompt_file}" | grep -qF '77'; then
    fail "プロンプトに ${AG} と 77 をどちらも含む行が無い"
  fi
  if grep -qF -- "${OLD}" "${prompt_file}"; then
    fail "プロンプトに「${OLD}」の文字列が残っている"
  fi
else
  fail "チェック s2-c2: を含むプロンプトが無いので中身を確かめられない"
fi

if [ "${ok}" -ne 1 ]; then
  exit 1
fi
echo "通った: s2-c2 は passed、プロンプトは 1 つ（書き直しなし）、置かれたスクリプトに 2 つの印を渡す形があり、頼みに新しい決まりがある"
exit 0
