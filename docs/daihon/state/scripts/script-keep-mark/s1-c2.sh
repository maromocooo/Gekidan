#!/usr/bin/env bash
# daihon-check: script-keep-mark/s1-c2
# def-hash: sha256:e7938de86942371d95a1b94add5f3d11c4fb5be25338d513626e9662899fb090
# 偽の強いモデルが、空でない値を付ける書き方と目印を調べるだけの書き方の下書きを返したとき、
# 見張りが書き直しを頼まずにそのまま置き、s2-c2 が passed になるかを確かめる。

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

# --- 偽の強いモデル（s1-c1 と同じもの。目印を外す書き方の文字列は分けてつないで作る）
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

# --- 見本の写しを作り、s2-c2 を足す
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md \
  && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

FAKE_MODE=outer KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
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
if [ -d "${T}/prompts" ]; then
  np="$(grep -l 'チェック s2-c2:' "${T}/prompts"/* 2>/dev/null | wc -l | tr -d ' ')"
fi
echo "s2-c2 のプロンプトの数=${np}"
if [ "${np}" -ne 1 ]; then
  fail "チェック s2-c2: を含むプロンプトがちょうど 1 つではない（${np} 個）"
fi

# --- 期待 3: 置かれた s2-c2.sh に DAIHON_AGENT=outer-test と [ -n "${DAIHON_AGENT:-}" ] がある
placed="daihon/state/scripts/session-start/s2-c2.sh"
if [ ! -f "${placed}" ]; then
  fail "${placed} が置かれていない"
else
  if ! grep -qF 'DAIHON_AGENT=outer-test' "${placed}"; then
    fail "置かれた s2-c2.sh に DAIHON_AGENT=outer-test が無い"
  fi
  if ! grep -qF '[ -n "${DAIHON_AGENT:-}" ]' "${placed}"; then
    fail "置かれた s2-c2.sh に目印を調べる書き方が無い"
  fi
fi

if [ "${ok}" -ne 1 ]; then
  exit 1
fi
echo "通った: s2-c2 は passed、プロンプトは 1 つ（書き直しなし）、置かれたスクリプトに空でない値を付ける行と目印を調べる行がある"
exit 0
