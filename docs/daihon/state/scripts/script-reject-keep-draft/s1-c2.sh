#!/usr/bin/env bash
# daihon-check: script-reject-keep-draft/s1-c2
# def-hash: sha256:f74f44f08693b3aa5110dd926ed5848d7fd17f460053c479d8bcc841699f66ec
# 偽の強いモデルが毎回、bash -n の通らない下書きを返したとき、見張りが書き直しの上限で打ち切って置かず、
# 最後の下書きを .kantoku/verify/ の下（drafts・rerun・lint 以外）に残し、その場所を --json の出力に出すかを確かめる。
# 出力に出る下書きの場所は、最初の 1 つだけでなく全部を見る（s1-c3 などの下書きの場所も出るため）。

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

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ作りに badsyntax を足す）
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
      badsyntax)
        body='set -euo pipefail
if then' ;;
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

FAKE_MODE=badsyntax KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "kantoku watch exit=${code}"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: s2-c2.sh が置かれていない
placed="daihon/state/scripts/session-start/s2-c2.sh"
if [ -e "${placed}" ]; then
  fail "${placed} が置かれている"
fi

# --- 期待 2: out.json の中の .kantoku/verify/…sh の文字列（drafts・rerun・lint 以外）を全部見て、
#     ファイルがあり、session-start/s2-c2 の見出しの行と if then の行があるものが 1 つ以上ある
cands=0
found=""
while IFS= read -r p; do
  case "${p}" in
    .kantoku/verify/drafts/*|.kantoku/verify/rerun/*|.kantoku/verify/lint/*) continue ;;
  esac
  cands=$((cands + 1))
  echo "下書きの場所の候補=${p}"
  [ -f "${p}" ] || continue
  grep -qF '# daihon-check: session-start/s2-c2' "${p}" || continue
  if grep -qF 'if then' "${p}"; then
    found="${p}"
    break
  fi
done < <(grep -oE '\.kantoku/verify/[^[:space:]`"'"'"'）」)]*\.sh' "${D}/out.json" | sort -u)

if [ "${cands}" -eq 0 ]; then
  fail "out.json に、drafts・rerun・lint 以外の .kantoku/verify/…sh の場所が無い"
elif [ -z "${found}" ]; then
  fail "out.json に出た下書きの場所のどれにも、ファイルがあって # daihon-check: session-start/s2-c2 と if then の行があるものが無い"
else
  echo "残した下書き=${found}"
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- out.json の s2-c2 の所"
  jq -c '[.. | objects | select(.check? == "s2-c2")]' "${D}/out.json" 2>/dev/null | head -c 2000; echo
  echo "--- err.txt の末尾"
  tail -n 10 "${D}/err.txt"
  exit 1
fi
echo "通った: s2-c2.sh は置かれず、out.json に残した下書きの場所が出て、その下書きに見出しと if then の行が残っている"
exit 0
