#!/usr/bin/env bash
# daihon-check: fix-verify-pending/s1-c4
# def-hash: sha256:684d2aef9185099b867fb137e232fda79f2a83dc8363fa72e80b836529a8e8bb
# 見本の台本を一時フォルダに写し、落ちているチェックが無く s1-c3 が検証待ちの session-start を名指しして
# 強いモデルを設定しない（KANTOKU_STRONG_MODEL=none）まま kantoku fix を回す。exit=0 で、
# 最後の空でない行が「判定: merge してよい」で始まってその行に「検証待ち」と「確かめていない」があり、
# それより前に「検証待ち」と session-start/s1-c3 を含む行があり、開発役が呼ばれないかを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

ROOT="$(pwd)"
src="${ROOT}/Daihon/examples/v2"
sample="${ROOT}/Daihon/examples/sample-project"
for c in kantoku git; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない"; exit 77; }
done
[ -d "${src}" ] || { echo "Daihon/examples/v2 が見つからない"; exit 77; }
[ -x "${sample}/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
T="${d}/tools"
mkdir -p "${T}"

# 偽の強いモデル（s1-c1 と同じもの。このチェックでは設定しないので呼ばれないはず）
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

w="${d}/try-fixpending4"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

outf="${d}/try-fixpending4-out.txt"
SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh ${T}/worker.sh" > "${outf}"
code=$?
echo "exit=${code}"
cat "${outf}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -eq 0 ] || ng "exit=${code}（0 のはず）"

# 最後の空でない行が「判定: merge してよい」で始まり、その行に「検証待ち」と「確かめていない」がある
last_no="$(awk 'NF { n = NR } END { print n + 0 }' "${outf}")"
last_line=""
[ "${last_no}" -gt 0 ] && last_line="$(sed -n "${last_no}p" "${outf}")"
case "${last_line}" in
  "判定: merge してよい"*) ;;
  *) ng "最後の空でない行が「判定: merge してよい」で始まらない: ${last_line}" ;;
esac
case "${last_line}" in
  *検証待ち*) ;;
  *) ng "判定の行に「検証待ち」がない" ;;
esac
case "${last_line}" in
  *確かめていない*) ;;
  *) ng "判定の行に「確かめていない」がない" ;;
esac

# 「検証待ち」と session-start/s1-c3 をどちらも含む行が判定の行より前にある
if [ "${last_no}" -gt 1 ] && head -n "$((last_no - 1))" "${outf}" | grep -F '検証待ち' | grep -qF 'session-start/s1-c3'; then
  :
else
  ng "判定の行より前に「検証待ち」と session-start/s1-c3 をどちらも含む行がない"
fi

# 開発役は呼ばれていない
[ -e "${T}/calls" ] && ng "\${T}/calls がある（開発役が呼ばれた）"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 強いモデルなしで exit=0、判定の行は「判定: merge してよい」で始まり検証待ちを確かめていないと言い、その前に検証待ちの session-start/s1-c3 が出て、開発役は呼ばれなかった"
exit 0
