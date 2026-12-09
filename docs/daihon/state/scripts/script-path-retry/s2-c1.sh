#!/usr/bin/env bash
# daihon-check: script-path-retry/s2-c1
# def-hash: sha256:8b03e05b561f5596283a3c6a2558513b8e45f6cb533b70fe84180a9579ea100e
# 偽の強いモデルが毎回、絶対パスの入った下書きを返したとき、見張りが書き直しの上限（2 回）で
# 打ち切り、s2-c2.sh を置かず、出力に「絶対パス」「2 回書き直させても」を出すかを確かめる。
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

FAKE_MODE=abspath KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force > "${D}/out.txt" 2>&1
code=$?
echo "kantoku watch exit=${code}"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: s2-c2.sh が無い
placed="daihon/state/scripts/session-start/s2-c2.sh"
if [ -e "${placed}" ]; then
  fail "${placed} が置かれている"
fi

# --- 期待 2: s2-c2 の記録が passed ではない
state="$(jq -r '.checks["s2-c2"].result.state // empty' daihon/state/scenarios/session-start.json 2>/dev/null)"
echo "s2-c2 記録=${state:-なし}"
if [ "${state}" = "passed" ]; then
  fail "s2-c2 の記録が passed になっている"
fi

# --- 期待 3: チェック s2-c2: を含むプロンプトがちょうど 3 つ
np=0
if [ -d "${T}/prompts" ]; then
  np="$(grep -l 'チェック s2-c2:' "${T}/prompts"/* 2>/dev/null | wc -l | tr -d ' ')"
fi
echo "s2-c2 のプロンプトの数=${np}"
if [ "${np}" -ne 3 ]; then
  fail "チェック s2-c2: を含むプロンプトがちょうど 3 つではない（${np} 個）"
fi

# --- 期待 4: out.txt の s2-c2 を含む行のどれかに 絶対パス と 2 回書き直させても がある
if ! grep 's2-c2' "${D}/out.txt" | grep '絶対パス' | grep -qF '2 回書き直させても'; then
  fail "out.txt の s2-c2 を含む行に、絶対パス と 2 回書き直させても の両方を含む行が無い"
fi

# --- 期待 5: out.txt に 次の見張りで強いモデルに書き直させる が無い
if grep -qF '次の見張りで強いモデルに書き直させる' "${D}/out.txt"; then
  fail "out.txt に 次の見張りで強いモデルに書き直させる が出ている"
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- out.txt の s2-c2 を含む行"
  grep 's2-c2' "${D}/out.txt" | sed "s/some""one/<x>/g" | head -n 20
  exit 1
fi
echo "通った: s2-c2.sh は置かれず記録も passed ではない。プロンプトは 3 つで、出力に絶対パスのため 2 回書き直させても置かなかったことが出て、次の見張りに回すとは言わない"
exit 0
