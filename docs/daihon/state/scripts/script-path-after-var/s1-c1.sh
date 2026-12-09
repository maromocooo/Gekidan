#!/usr/bin/env bash
# daihon-check: script-path-after-var/s1-c1
# def-hash: sha256:1c589c8089e447812e1ab31ddce0fedb1aefeacc0ddec4be73c44a3995e8eac7
# 偽の強いモデルが、変数のすぐあとに home・Users のフォルダを続ける下書き（s2-c2）と、
# 引用符のすぐあとに本物のホームの絶対パスを書く下書き（s2-c3）を返したとき、
# s2-c2 は書き直しなしで置かれて passed になり、s2-c3 は絶対パスとして置かれないかを確かめる。
# ホームの形の文字列は、このスクリプト自身が検査に当たらないよう、分けてつないで作る。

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
HOME_A="/ho""me/alice"
WANT_LINE='"${d}'"${HOME_A}"'"'

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ作り。本文はチェックの id で選ぶ）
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
    draft=$(printf '%s\n' "$prompt" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
    mkdir -p "$(dirname "$draft")"
    h="/ho""me/alice"
    us="/Us""ers/alice"
    case "$id" in
      s2-c2)
        body='set -euo pipefail
d=$(mktemp -d)
mkdir -p "${d}'"${h}"'" "$(cd "$d" && pwd)'"${us}"'"
rm -rf "$d"
echo ok' ;;
      s2-c3)
        body='set -euo pipefail
X="'"${h}"'/x"
printf '"'"'%s\n'"'"' "$X" >/dev/null
echo ok' ;;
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

# --- 見本の写しを作り、s2-c2 と s2-c3 を足す（足すチェックに、それぞれ違う語を 1 つ足したもの）
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
{ printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha をいま実行する → 終了コード 0 でちゃんと終わる'
  printf '%s\n' '- [auto] s2-c3: 空の SAMPLE_CLI_HOME で sample-cli init alpha を改めて実行する → 終了コード 0 で無事に終わる'
} >> daihon/scenarios/session-start.md \
  && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "kantoku watch exit=${code}"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: s2-c2 が passed
state2="$(jq -r '.checks["s2-c2"].result.state // empty' daihon/state/scenarios/session-start.json 2>/dev/null)"
json2="$(jq -r '[.. | objects | select(.check? == "s2-c2") | .result? // empty] | first // empty' "${D}/out.json" 2>/dev/null)"
echo "s2-c2 記録=${state2:-なし} 出力=${json2:-なし}"
if [ "${state2}" != "passed" ] && [ "${json2}" != "passed" ]; then
  fail "s2-c2 が passed になっていない（記録: ${state2:-なし}、出力: ${json2:-なし}）"
fi

# --- 期待 2: s2-c2.sh があり、つないで作った WANT_LINE（変数 d のあとに home の alice）を含む行がある
placed2="daihon/state/scripts/session-start/s2-c2.sh"
if [ ! -f "${placed2}" ]; then
  fail "${placed2} が置かれていない"
elif ! grep -qF "${WANT_LINE}" "${placed2}"; then
  fail "置かれた s2-c2.sh に、変数のあとに home のフォルダを続けた行が無い"
fi

# --- 期待 3: チェック s2-c2: を含むプロンプトがちょうど 1 つ
np=0
if [ -d "${T}/prompts" ]; then
  np="$(grep -l 'チェック s2-c2:' "${T}/prompts"/* 2>/dev/null | wc -l | tr -d ' ')"
fi
echo "s2-c2 のプロンプトの数=${np}"
if [ "${np}" -ne 1 ]; then
  fail "チェック s2-c2: を含むプロンプトがちょうど 1 つではない（${np} 個）"
fi

# --- 期待 4: s2-c3.sh が無い
placed3="daihon/state/scripts/session-start/s2-c3.sh"
if [ -e "${placed3}" ]; then
  fail "${placed3} が置かれている"
fi

# --- 期待 5: s2-c3 の記録が passed ではない
state3="$(jq -r '.checks["s2-c3"].result.state // empty' daihon/state/scenarios/session-start.json 2>/dev/null)"
echo "s2-c3 記録=${state3:-なし}"
if [ "${state3}" = "passed" ]; then
  fail "s2-c3 の記録が passed になっている"
fi

# --- 期待 6: out.json と err.txt をつないだ文の、s2-c3 を含む行のどれかに 絶対パス がある
if ! cat "${D}/out.json" "${D}/err.txt" | grep 's2-c3' | grep -q '絶対パス'; then
  fail "out.json と err.txt の s2-c3 を含む行に 絶対パス が無い"
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- s2-c2・s2-c3 を含む行（先頭 20 行）"
  cat "${D}/out.json" "${D}/err.txt" | grep -E 's2-c[23]' | cut -c1-400 | head -n 20
  exit 1
fi
echo "通った: s2-c2 は書き直しなしで passed になり置かれ、s2-c3 は絶対パスとして置かれず passed でもない"
exit 0
