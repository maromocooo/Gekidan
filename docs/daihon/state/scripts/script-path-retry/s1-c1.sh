#!/usr/bin/env bash
# daihon-check: script-path-retry/s1-c1
# def-hash: sha256:33e32564bcf2c518ddee04814a7f0af848cf186fae3ca9a6c8c1ef90187a9169
# 偽の強いモデルが 1 回目だけ絶対パスの入った下書きを返したとき、見張りがそれを置かずに
# 同じ見張りの中で書き直させ、書き直した下書きで s2-c2 が passed になるかを確かめる。
# 絶対パスの文字列は、このスクリプト自身が検査に当たらないよう、分けてつないで作る。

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

# 絶対パスの一部（分けてつなぐ）
USERS="/Us""ers/"
SECRET="some""one"

# --- 偽の強いモデル（script-reject-keep-draft の s1-c1 と同じ作りに abspath-once を足す）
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
    a="/Us""ers/some""one/w"
    abs_body="set -euo pipefail
P=${a}
printf '%s\\n' \"\$P\" >/dev/null
echo ok"
    case "${FAKE_MODE:-good}" in
      unset)
        if [ "$k" -le 1 ]; then body="set -euo pipefail; ${u}; echo ok"; else body='set -euo pipefail; echo ok'; fi ;;
      outer)
        body='set -euo pipefail; DAIHON_AGENT=outer-test true; [ -n "${DAIHON_AGENT:-}" ] || true; echo ok' ;;
      abspath)
        body="$abs_body" ;;
      abspath-once)
        if [ "$k" -le 1 ]; then body="$abs_body"; else body='set -euo pipefail
echo ok'; fi ;;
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

FAKE_MODE=abspath-once KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force > "${D}/out.txt" 2>&1
code=$?
echo "kantoku watch exit=${code}"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: s2-c2 が passed
state="$(jq -r '.checks["s2-c2"].result.state // empty' daihon/state/scenarios/session-start.json 2>/dev/null)"
echo "s2-c2 記録=${state:-なし}"
if [ "${state}" != "passed" ]; then
  fail "s2-c2 の記録が passed になっていない（${state:-なし}）"
fi

# --- 期待 2: 置かれた s2-c2.sh があり、/Users/ も someone も含まない
placed="daihon/state/scripts/session-start/s2-c2.sh"
if [ ! -f "${placed}" ]; then
  fail "${placed} が置かれていない"
else
  if grep -qF "${USERS}" "${placed}"; then
    fail "置かれた s2-c2.sh に /Users/ が含まれている"
  fi
  if grep -qF "${SECRET}" "${placed}"; then
    fail "置かれた s2-c2.sh に元の文字（ユーザー名）が含まれている"
  fi
fi

# --- 期待 3: チェック s2-c2: を含むプロンプトがちょうど 2 つ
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

# --- 期待 4: 2 つ目に P=~/w と 絶対パス があり、someone が無い
if [ "${np}" -ge 2 ]; then
  p2="${prompts[1]}"
  if ! grep -qF 'P=~/w' "${p2}"; then
    fail "2 つ目の s2-c2 のプロンプトに P=~/w が無い"
  fi
  if ! grep -qF '絶対パス' "${p2}"; then
    fail "2 つ目の s2-c2 のプロンプトに 絶対パス が無い"
  fi
  if grep -qF "${SECRET}" "${p2}"; then
    fail "2 つ目の s2-c2 のプロンプトに伏せ字にしていない元の文字が出ている"
  fi
fi

# --- 期待 5: out.txt の s2-c2 を含む行のどれかに 絶対パス と 書き直させ がある
if ! grep 's2-c2' "${D}/out.txt" | grep '絶対パス' | grep -qF '書き直させ'; then
  fail "out.txt の s2-c2 を含む行に、絶対パス と 書き直させ の両方を含む行が無い"
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- out.txt の s2-c2 を含む行"
  grep 's2-c2' "${D}/out.txt" | sed "s/${SECRET}/<x>/g" | head -n 20
  exit 1
fi
echo "通った: s2-c2 は絶対パスのため書き直されたあと passed、置かれたスクリプトに絶対パスが無く、プロンプトは 2 つで 2 つ目に伏せ字の当たった行と決まりがある"
exit 0
