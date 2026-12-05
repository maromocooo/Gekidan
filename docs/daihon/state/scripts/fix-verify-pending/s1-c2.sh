#!/usr/bin/env bash
# daihon-check: fix-verify-pending/s1-c2
# def-hash: sha256:aae7ce6bc70fcf316f8bd39c02288ff929c951f57889055f680c30d3e7aa0a6d
# 見本の台本を一時フォルダに写し、落ちているチェックが無く s1-c3 が検証待ちの session-start を名指しして
# kantoku fix を回す。偽の強いモデルを FAKE_MODE=fail で使い、検証待ちの s1-c3 を先に確かめて落ち、
# 開発役が 1 回呼ばれて「判定: merge しない」で終わるかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

ROOT="$(pwd)"
src="${ROOT}/Daihon/examples/v2"
sample="${ROOT}/Daihon/examples/sample-project"
for c in kantoku git jq; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない"; exit 77; }
done
[ -d "${src}" ] || { echo "Daihon/examples/v2 が見つからない"; exit 77; }
[ -x "${sample}/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
T="${d}/tools"
mkdir -p "${T}"

# 偽の強いモデル: プロンプトを ${T}/prompts/ に通し番号で残し、下書きの場所に見出し 2 行と本文を書く
cat > "${T}/fake-strong.sh" <<'EOF'
#!/bin/sh
T_DIR=$(cd "$(dirname "$0")" && pwd)
prompt=$(cat)
mkdir -p "${T_DIR}/prompts"
n=$(ls "${T_DIR}/prompts" | wc -l | tr -d ' ')
n=$((n + 1))
printf '%s\n' "${prompt}" > "${T_DIR}/prompts/${n}.txt"
draft=$(printf '%s\n' "${prompt}" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
if [ -n "${draft}" ]; then
  mkdir -p "$(dirname "${draft}")"
  { echo '#!/usr/bin/env bash'
    printf '%s\n' "${prompt}" | grep -E '^# (daihon-check|def-hash):' | head -n 2
    if [ "${FAKE_MODE:-}" = fail ]; then
      echo "set -euo pipefail; echo 'NG: まだ作っていない'; exit 1"
    else
      echo 'set -euo pipefail; echo ok'
    fi; } > "${draft}"
fi
if [ "${FAKE_MODE:-}" = fail ]; then
  echo 'KANTOKU_VERIFY_RESULT: failed'
  echo 'KANTOKU_VERIFY_CAUSE: product'
  echo 'KANTOKU_VERIFY_SUMMARY: fake: まだ作っていない'
else
  echo 'KANTOKU_VERIFY_RESULT: passed'
  echo 'KANTOKU_VERIFY_SUMMARY: fake: echo ok のスクリプトを書いた'
fi
EOF

# 偽の開発役: 呼ばれるたびに ${T}/calls に 1 行足し、何も変えない
cat > "${T}/worker.sh" <<'EOF'
#!/bin/sh
T_DIR=$(cd "$(dirname "$0")" && pwd)
cat >/dev/null
echo called >> "${T_DIR}/calls"
echo 'KANTOKU_SUMMARY: 何も変えていない'
EOF

w="${d}/try-fixpending2"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

outf="${d}/try-fixpending2-out.txt"
FAKE_MODE=fail SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh ${T}/worker.sh" > "${outf}"
code=$?
cat "${outf}"
echo "(kantoku fix の終了コード: ${code})"

fail=0
ng() { echo "NG: $1"; fail=1; }

# 最後の空でない行が「判定: merge しない」で始まる
last_no="$(awk 'NF { n = NR } END { print n + 0 }' "${outf}")"
last_line=""
[ "${last_no}" -gt 0 ] && last_line="$(sed -n "${last_no}p" "${outf}")"
case "${last_line}" in
  "判定: merge しない"*) ;;
  *) ng "最後の空でない行が「判定: merge しない」で始まらない: ${last_line}" ;;
esac

# それより前の行
before="${d}/before.txt"
: > "${before}"
if [ "${last_no}" -gt 1 ]; then
  head -n "$((last_no - 1))" "${outf}" > "${before}"
fi

# 「検証待ち」と「session-start/s1-c3」をどちらも含む行がある
grep -F '検証待ち' "${before}" | grep -qF 'session-start/s1-c3' \
  || ng "判定の行より前に「検証待ち」と session-start/s1-c3 をどちらも含む行がない"

# session-start/s1-c3 が落ちたと出る行がある
grep -F 'session-start/s1-c3' "${before}" | grep -qF '落ちた' \
  || ng "判定の行より前に session-start/s1-c3 が落ちたと出る行がない"

# 開発役が 1 回呼ばれた
calls=0
[ -f "${T}/calls" ] && calls="$(wc -l < "${T}/calls" | tr -d ' ')"
[ "${calls}" = "1" ] || ng "wc -l < \${T}/calls が ${calls}（1 のはず）"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 検証待ちの s1-c3 を先に確かめて落ち、開発役が 1 回呼ばれて「判定: merge しない」で終わった"
exit 0
