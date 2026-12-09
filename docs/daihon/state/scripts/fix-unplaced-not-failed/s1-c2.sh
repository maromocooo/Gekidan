#!/usr/bin/env bash
# daihon-check: fix-unplaced-not-failed/s1-c2
# def-hash: sha256:e412a3ebc20f77062a5f7b87dbdc5c61b07e22b101e4eec568853a77e67a1361
# s1-c1 と同じ偽物と写しで kantoku fix --json を打ち、締めの unverified の
# session-start/s1-c3 の項目に unplaced: true と、残した下書きの場所（.kantoku/verify/…sh）が入り、
# 写しの下にそのファイルがあるかを確かめる。
# 絶対パスの文字列は、このスクリプト自身が検査に当たらないよう、分けてつないで作る。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku git jq; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない"; exit 77; }
done

ROOT="$(pwd)"
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が見つからない"; exit 77; }
[ -x "${ROOT}/Daihon/examples/sample-project/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; }

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
T="${D}/tools"
mkdir -p "${T}"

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
  kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh ${T}/worker.sh" --json \
  > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "kantoku fix exit=${code}"

ok=1
fail() { echo "NG: $1"; ok=0; }

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  echo "NG: out.json が JSON として読めない"
  echo "--- err.txt（末尾）"; tail -n 20 "${D}/err.txt"
  exit 1
fi

# --- 期待 1: unplaced が true
unplaced="$(jq -r '.unverified[] | select(.check == "session-start/s1-c3") | .unplaced' "${D}/out.json" 2>/dev/null)"
echo "unplaced=${unplaced:-なし}"
[ "${unplaced}" = "true" ] || fail "unverified の session-start/s1-c3 の unplaced が true でない: ${unplaced:-なし}"

# --- 期待 2: draft が .kantoku/verify/ で始まり .sh で終わり、写しの下にそのファイルがある
draft="$(jq -r '.unverified[] | select(.check == "session-start/s1-c3") | .draft' "${D}/out.json" 2>/dev/null)"
echo "draft=${draft:-なし}"
case "${draft}" in
  .kantoku/verify/*.sh)
    [ -f "${D}/w/${draft}" ] || fail "写しの下に draft のファイルが無い: ${draft}" ;;
  *)
    fail "unverified の session-start/s1-c3 の draft が .kantoku/verify/ で始まり .sh で終わらない: ${draft:-なし}" ;;
esac

if [ "${ok}" -ne 1 ]; then
  echo "--- out.json の unverified"
  jq -c '.unverified' "${D}/out.json" | sed 's/some''one/<x>/g'
  exit 1
fi
echo "通った: unverified の session-start/s1-c3 に unplaced: true と、写しの下にある下書きの場所が入っていた"
exit 0
