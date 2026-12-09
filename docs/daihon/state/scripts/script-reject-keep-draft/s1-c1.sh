#!/usr/bin/env bash
# daihon-check: script-reject-keep-draft/s1-c1
# def-hash: sha256:f25579a7e2490ea8d5d9be1ac4a882aedca40bf20efee9ff49398d718abb0b42
# 偽の強いモデルが毎回、絶対パスの入った下書きを返したとき、見張りがそれを置かず、
# 下書きを .kantoku/verify/ の下（drafts・rerun・lint 以外）に残し、当たった行を伏せ字で出すかを確かめる。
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

# 絶対パス（分けてつなぐ）
ABS_LINE="P=/Us""ers/someone/w"
SECRET="some""one"

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ作りに abspath を足す）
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
    case "${FAKE_MODE:-good}" in
      unset)
        if [ "$k" -le 1 ]; then body="set -euo pipefail; ${u}; echo ok"; else body='set -euo pipefail; echo ok'; fi ;;
      outer)
        body='set -euo pipefail; DAIHON_AGENT=outer-test true; [ -n "${DAIHON_AGENT:-}" ] || true; echo ok' ;;
      abspath)
        body="set -euo pipefail
P=${a}
printf '%s\\n' \"\$P\" >/dev/null
echo ok" ;;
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

# --- 期待 1: s2-c2.sh が置かれていない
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

# --- 期待 3: s2-c2 を含む行に P=~/w がある
if ! grep 's2-c2' "${D}/out.txt" | grep -qF 'P=~/w'; then
  fail "out.txt の s2-c2 を含む行に P=~/w が無い"
fi

# --- 期待 4・5: s2-c2 を含む行にある .kantoku/verify/…sh の場所（drafts・rerun・lint 以外）を全部見て、
#     ファイルがあり見出しの行と絶対パスの行があるものが 1 つ以上ある
cands=0
found=""
while IFS= read -r p; do
  [ -n "${p}" ] || continue
  case "${p}" in
    .kantoku/verify/drafts/*|.kantoku/verify/rerun/*|.kantoku/verify/lint/*) continue ;;
  esac
  cands=$((cands + 1))
  echo "下書きの場所の候補=${p}"
  if [ -f "${p}" ] && grep -qF '# daihon-check: session-start/s2-c2' "${p}" && grep -qxF "${ABS_LINE}" "${p}"; then
    found="${p}"
  fi
done < <(grep 's2-c2' "${D}/out.txt" | grep -oE '\.kantoku/verify/[^[:space:]`"'"'"'）」)]*\.sh' | sort -u)
echo "残した下書き=${found:-なし}"
if [ "${cands}" -eq 0 ]; then
  fail "out.txt の s2-c2 を含む行に、drafts・rerun・lint 以外の .kantoku/verify/…sh の場所が無い"
elif [ -z "${found}" ]; then
  fail "s2-c2 を含む行にある .kantoku/verify/…sh の場所（${cands} 個）に、ファイルがあって # daihon-check: session-start/s2-c2 の行と絶対パスの行（P=… /w）の両方があるものが無い"
fi

# --- 期待 6: out.txt に元の文字が出ていない
if grep -qF "${SECRET}" "${D}/out.txt"; then
  fail "out.txt に伏せ字にしていない元の文字が出ている"
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- out.txt の s2-c2 を含む行"
  grep 's2-c2' "${D}/out.txt" | sed "s/${SECRET}/<x>/g" | head -n 20
  exit 1
fi
echo "通った: s2-c2.sh は置かれず記録も passed ではない。出力に伏せ字の当たった行と残した下書きの場所が出て、下書きに見出しと元の行が残っている"
exit 0
