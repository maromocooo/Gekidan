#!/usr/bin/env bash
# daihon-check: script-start-busy-retry/s2-c1
# def-hash: sha256:957ff0ff1176aa154c93df71048eb10c89985bf89fbc099fea415c702d520a8a
# 偽の強いモデルが s2-c2 の 1 回目に「続けて 2 回走らせると 1 回目だけ落ちる」下書きを返したとき、
# 見張りが書き直させ、その理由（書き直させた・続けて 2 回走らせた結果が違った）が
# --json の summary と状態の記録の根拠に出ることを確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku jq git; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからない" >&2; exit 77
  fi
done

ROOT="$(pwd)"
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "Daihon/examples の見本が無い" >&2; exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
T="${D}/tools"
mkdir -p "${T}"

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ作り。FAKE_MODE に flaky-once を足す）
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
    case "${FAKE_MODE:-good}" in
      flaky-once)
        if [ "$id" = "s2-c2" ] && [ "$k" -le 1 ]; then
          body="set -euo pipefail
if [ -e .flaky-mark ]; then rm -f .flaky-mark; echo ok; else : > .flaky-mark; echo 'first run differs' >&2; exit 1; fi"
        else
          body="set -euo pipefail
echo ok"
        fi ;;
      *)
        body="set -euo pipefail
echo ok" ;;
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
  && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

FAKE_MODE=flaky-once KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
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

# --- 期待 2: チェック s2-c2: を含むプロンプトがちょうど 2 つ
np=0
if [ -d "${T}/prompts" ]; then
  np="$(grep -l 'チェック s2-c2:' "${T}/prompts"/* 2>/dev/null | wc -l | tr -d ' ')"
fi
echo "s2-c2 のプロンプトの数=${np}"
if [ "${np}" -ne 2 ]; then
  fail "チェック s2-c2: を含むプロンプトがちょうど 2 つではない（${np} 個）"
fi

# --- 期待 3: out.json の s2-c2 の summary に 2 つの語
summary="$(jq -r '[.. | objects | select(.check? == "s2-c2") | .summary? // empty] | map(tostring) | join("\n")' "${D}/out.json" 2>/dev/null)"
echo "out.json の s2-c2 の summary=${summary}"
for w in '書き直させた' '続けて 2 回走らせた結果が違った'; do
  if ! printf '%s' "${summary}" | grep -qF -- "${w}"; then
    fail "out.json の s2-c2 の summary に「${w}」が無い"
  fi
done

# --- 期待 4: 状態の記録の s2-c2 の根拠の一言に 2 つの語
evidence="$(jq -r '.checks["s2-c2"].result.evidence // empty | if type == "object" then (.summary // empty | tostring) elif type == "string" then . else tostring end' daihon/state/scenarios/session-start.json 2>/dev/null)"
echo "記録の s2-c2 の根拠=${evidence}"
for w in '書き直させた' '続けて 2 回走らせた結果が違った'; do
  if ! printf '%s' "${evidence}" | grep -qF -- "${w}"; then
    fail "記録の s2-c2 の根拠に「${w}」が無い"
  fi
done

# --- 期待 5: 置かれた s2-c2.sh があり、.flaky-mark を含まない
placed="daihon/state/scripts/session-start/s2-c2.sh"
if [ ! -f "${placed}" ]; then
  fail "${placed} が置かれていない"
elif grep -qF '.flaky-mark' "${placed}"; then
  fail "置かれた s2-c2.sh に .flaky-mark が残っている"
fi

# --- 期待 6: 写しのルートに .flaky-mark が残っていない
if [ -e .flaky-mark ]; then
  fail "写しのルートに .flaky-mark が残っている"
fi

if [ "${ok}" -ne 1 ]; then
  exit 1
fi
echo "通った: s2-c2 は書き直しのあと passed、プロンプトは 2 つ、summary と根拠に書き直させた理由があり、置かれたスクリプトと写しに .flaky-mark が無い"
exit 0
