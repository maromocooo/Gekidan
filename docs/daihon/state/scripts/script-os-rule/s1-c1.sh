#!/usr/bin/env bash
# daihon-check: script-os-rule/s1-c1
# def-hash: sha256:a29342241fcb1885bbb613143da76496e0f140c12c4841c2fea3381fc0b0ba00
# 見張りが強いモデルに再実行用スクリプトを書かせるときのプロンプトに、
# OS に依存するコマンドの決まり（77 で抜ける・macOS を確かめる）が入り、
# 前からある 2 つの印の決まりと環境を空にするときの書き方も残っていることを確かめる。
# 偽の強いモデルと写しの作りは script-keep-mark の s1-c1 と同じ（FAKE_MODE=good）。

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

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ作り）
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

# --- 見本の写しを作り、s2-c2 を 1 個だけ足す
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md \
  && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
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

# --- s2-c2 のプロンプトを探す
prompt=""
if [ -d "${T}/prompts" ]; then
  prompt="$(grep -l 'チェック s2-c2:' "${T}/prompts"/* 2>/dev/null | sort | head -n 1)"
fi
if [ -z "${prompt}" ]; then
  fail "\$T/prompts/ に チェック s2-c2: を含むプロンプトが無い"
  exit 1
fi
echo "s2-c2 のプロンプト=$(basename "${prompt}")"

# --- 期待 2: 「OS に依存」と 77 をどちらも含む行があり、その行かすぐ下の行に macOS がある
if ! awk '
  { line[NR] = $0 }
  END {
    for (i = 1; i <= NR; i++) {
      if (index(line[i], "OS に依存") > 0 && index(line[i], "77") > 0) {
        if (index(line[i], "macOS") > 0) exit 0
        if (i < NR && index(line[i + 1], "macOS") > 0) exit 0
      }
    }
    exit 1
  }' "${prompt}"; then
  if grep 'OS に依存' "${prompt}" | grep -q '77'; then
    fail "プロンプトの「OS に依存」と 77 を含む行にも、そのすぐ下の行にも macOS が無い"
  else
    fail "プロンプトに「OS に依存」と 77 をどちらも含む行が無い"
  fi
fi

# --- 期待 3: DAIHON_AGENT と 77 をどちらも含む行
if ! grep 'DAIHON_AGENT' "${prompt}" | grep -q '77'; then
  fail "プロンプトに DAIHON_AGENT と 77 をどちらも含む行が無い"
fi

# --- 期待 4: GEKIDAN_INSIDE_RUN と 77 をどちらも含む行
if ! grep 'GEKIDAN_INSIDE_RUN' "${prompt}" | grep -q '77'; then
  fail "プロンプトに GEKIDAN_INSIDE_RUN と 77 をどちらも含む行が無い"
fi

# --- 期待 5: 環境を空にする書き方と 2 つの印を渡す書き方をどれも含む行（文字列は分けてつなぐ）
A='DAIHON_AGENT="${DAIHON_AGENT-}"'
G='GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}"'
E="en""v -i"
if ! grep -F "${E}" "${prompt}" | grep -F "${A}" | grep -qF "${G}"; then
  fail "プロンプトに、環境を空にする書き方と 2 つの印を渡す書き方をどれも含む行が無い"
fi

if [ "${ok}" -ne 1 ]; then
  exit 1
fi
echo "通った: s2-c2 は passed、プロンプトに OS の決まり（77・macOS）と前からある 2 つの印の決まりと環境を空にする書き方がある"
exit 0
