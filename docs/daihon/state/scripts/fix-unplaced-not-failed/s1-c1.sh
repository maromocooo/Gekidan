#!/usr/bin/env bash
# daihon-check: fix-unplaced-not-failed/s1-c1
# def-hash: sha256:fd8367aa88980d32fb33301241f83bee646512956f192940c5706378f792b675
# 偽の強いモデルが毎回、絶対パスの入った下書きを書くとき、kantoku fix の締めが
# s1-c3 を「落ちた」ではなく「確かめられなかった／再実行用スクリプトが置かれなかった」と言い、
# 残した下書きの場所と、それを見る次の一手を出すかを確かめる。
# 絶対パスの文字列は、このスクリプト自身が検査に当たらないよう、分けてつないで作る。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku git; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない"; exit 77; }
done

ROOT="$(pwd)"
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が見つからない"; exit 77; }
[ -x "${ROOT}/Daihon/examples/sample-project/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; }

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
T="${D}/tools"
mkdir -p "${T}"

SECRET="some""one"

# --- 偽の強いモデル（script-reject-keep-draft の s1-c1 と同じ）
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

# --- 偽の開発役（fix-verify-pending の s1-c1 と同じ。呼ばれるたびに calls に 1 行足し、何も変えない）
cat > "${T}/worker.sh" <<'EOF'
#!/bin/sh
T_DIR=$(cd "$(dirname "$0")" && pwd)
cat >/dev/null
echo called >> "${T_DIR}/calls"
echo 'KANTOKU_SUMMARY: 何も変えていない'
EOF

cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

FAKE_MODE=abspath SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh ${T}/worker.sh" > "${D}/out.txt" 2>&1
code=$?
echo "kantoku fix exit=${code}"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: 最後の空でない行が「判定: merge しない」で始まる
last_line="$(awk 'NF { l = $0 } END { print l }' "${D}/out.txt")"
case "${last_line}" in
  "判定: merge しない"*) ;;
  *) fail "最後の空でない行が「判定: merge しない」で始まらない: ${last_line}" ;;
esac

# --- 期待 2: session-start/s1-c3 を含む行のどれかに、確かめられなかった・再実行用スクリプトが置かれなかった・
#     .kantoku/verify/…sh があり、その場所のファイルがある
found=""
while IFS= read -r line; do
  case "${line}" in
    *確かめられなかった*) ;;
    *) continue ;;
  esac
  case "${line}" in
    *再実行用スクリプトが置かれなかった*) ;;
    *) continue ;;
  esac
  while IFS= read -r p; do
    [ -n "${p}" ] || continue
    if [ -f "${p}" ]; then found="${p}"; break; fi
  done < <(printf '%s\n' "${line}" | grep -oE '\.kantoku/verify/[^[:space:]`"'"'"'）」)]*\.sh')
  [ -n "${found}" ] && break
done < <(grep -F 'session-start/s1-c3' "${D}/out.txt")
echo "下書きの場所=${found:-なし}"
if [ -z "${found}" ]; then
  fail "session-start/s1-c3 を含む行に、「確かめられなかった」「再実行用スクリプトが置かれなかった」と、ファイルのある .kantoku/verify/…sh の場所をそろえて持つものが無い"
fi

# --- 期待 3: 判定の行（最後の空でない行）を「。」で区切った文のうち、session-start/s1-c3 を含む文の
#     どれにも「落ち」も「検証待ち」も無く、そのどれかに「確かめられなかった」がある
rest="${last_line}"
n_sent=0
sent_ok=0
while :; do
  s="${rest%%。*}"
  case "${s}" in
    *session-start/s1-c3*)
      n_sent=$((n_sent + 1))
      case "${s}" in
        *落ち*) fail "判定の行の session-start/s1-c3 を含む文に「落ち」がある: ${s}" ;;
      esac
      case "${s}" in
        *検証待ち*) fail "判定の行の session-start/s1-c3 を含む文に「検証待ち」がある: ${s}" ;;
      esac
      case "${s}" in
        *確かめられなかった*) sent_ok=1 ;;
      esac
      ;;
  esac
  if [ "${s}" = "${rest}" ]; then break; fi
  rest="${rest#*。}"
done
if [ "${n_sent}" -eq 0 ]; then
  fail "判定の行に session-start/s1-c3 を含む文が無い"
elif [ "${sent_ok}" -ne 1 ]; then
  fail "判定の行の session-start/s1-c3 を含む文のどれにも「確かめられなかった」が無い"
fi

# --- 期待 3b: 判定の行のほかの、session-start/s1-c3 を含む行には「落ち」が無く、
#     そのうち「確かめられなかった」を含む行には「検証待ち」も無い
last_no="$(awk 'NF { n = NR } END { print n }' "${D}/out.txt")"
while IFS= read -r line; do
  case "${line}" in
    *落ち*) fail "判定の行のほかの session-start/s1-c3 を含む行に「落ち」がある: ${line}" ;;
  esac
  case "${line}" in
    *確かめられなかった*)
      case "${line}" in
        *検証待ち*) fail "判定の行のほかの session-start/s1-c3 と「確かめられなかった」を含む行に「検証待ち」がある: ${line}" ;;
      esac ;;
  esac
done < <(awk -v n="${last_no}" 'NR != n && index($0, "session-start/s1-c3") > 0' "${D}/out.txt")

# --- 期待 4: 「次の一手:」で始まる行に .kantoku/verify/ があり、「強いモデルを使える打ち方」が無い
next_lines="$(grep -E '^次の一手:' "${D}/out.txt")"
if [ -z "${next_lines}" ]; then
  fail "「次の一手:」で始まる行が無い"
else
  printf '%s\n' "${next_lines}" | grep -qF '.kantoku/verify/' \
    || fail "「次の一手:」で始まる行に .kantoku/verify/ が無い"
  if printf '%s\n' "${next_lines}" | grep -qF '強いモデルを使える打ち方'; then
    fail "「次の一手:」で始まる行に「強いモデルを使える打ち方」がある"
  fi
fi

# --- 期待 5: out.txt に元の文字が無い
if grep -qF "${SECRET}" "${D}/out.txt"; then
  fail "out.txt に伏せ字にしていない元の文字が出ている"
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- out.txt（末尾）"
  tail -n 30 "${D}/out.txt" | sed "s/${SECRET}/<x>/g"
  exit 1
fi
echo "通った: s1-c3 は落ちたではなく置かれなかったとして出て、下書きの場所と、それを見る次の一手が出た"
exit 0
