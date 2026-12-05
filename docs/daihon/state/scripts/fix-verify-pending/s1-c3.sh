#!/usr/bin/env bash
# daihon-check: fix-verify-pending/s1-c3
# def-hash: sha256:aee1bd70151e053db9c34a22baaba3fefef112f8cc10099e5999b6abb0ff980a
# 見本の台本を一時フォルダに写し、落ちているチェックが無く s1-c3 が検証待ちの session-start を名指しして
# --no-model と --dry-run で kantoku fix を回す。偽の強いモデルを既定のまま環境に置いても呼ばれず、
# 確かめずに残った検証待ちの s1-c3 が出て、--no-model では判定の行で検証待ちを確かめていないと言い、
# --dry-run では判定が出ず、開発役もタスクも無いかを確かめる。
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

w="${d}/try-fixpending3"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

# 偽の強いモデルは既定の FAKE_MODE のまま（環境から外しておく）
unset FAKE_MODE

outa="${d}/try-fixpending3-a.txt"
outb="${d}/try-fixpending3-b.txt"

SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-start --yes --no-model --max-retries 1 --worker "cmd:sh ${T}/worker.sh" > "${outa}"
a=$?
echo "a=${a}"
cat "${outa}"

KANTOKU_WORKER=none KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  kantoku fix --scenario session-start --dry-run > "${outb}"
b=$?
echo "b=${b}"
cat "${outb}"

tasks="$(ls .kantoku/tasks/ 2>/dev/null)"
echo "ls .kantoku/tasks/: ${tasks}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${a}" -eq 0 ] || ng "a=${a}（0 のはず）"
[ "${b}" -eq 0 ] || ng "b=${b}（0 のはず）"

# 2 つの標準出力のどちらにも「検証待ち」と session-start/s1-c3 をどちらも含む行がある
for f in "${outa}" "${outb}"; do
  name="$(basename "${f}")"
  grep -F '検証待ち' "${f}" | grep -qF 'session-start/s1-c3' \
    || ng "${name} に「検証待ち」と session-start/s1-c3 をどちらも含む行がない"
done

# a: 最後の空でない行が「判定: merge してよい」で始まり、その行に「検証待ち」と「確かめていない」がある
last_no="$(awk 'NF { n = NR } END { print n + 0 }' "${outa}")"
last_line=""
[ "${last_no}" -gt 0 ] && last_line="$(sed -n "${last_no}p" "${outa}")"
case "${last_line}" in
  "判定: merge してよい"*) ;;
  *) ng "a の最後の空でない行が「判定: merge してよい」で始まらない: ${last_line}" ;;
esac
case "${last_line}" in
  *検証待ち*) ;;
  *) ng "a の判定の行に「検証待ち」がない" ;;
esac
case "${last_line}" in
  *確かめていない*) ;;
  *) ng "a の判定の行に「確かめていない」がない" ;;
esac

# a: 「検証待ち」と session-start/s1-c3 をどちらも含む行は判定の行より前にある
if [ "${last_no}" -gt 1 ]; then
  head -n "$((last_no - 1))" "${outa}" | grep -F '検証待ち' | grep -qF 'session-start/s1-c3' \
    || ng "a の判定の行より前に「検証待ち」と session-start/s1-c3 をどちらも含む行がない"
else
  ng "a の判定の行より前に「検証待ち」と session-start/s1-c3 をどちらも含む行がない"
fi

# b: 「判定: 」で始まる行が無い
if grep -q '^判定: ' "${outb}"; then
  ng "b に「判定: 」で始まる行がある"
fi

# 強いモデルは呼ばれていない（prompts は無いか空）
if [ -d "${T}/prompts" ] && [ -n "$(ls -A "${T}/prompts" 2>/dev/null)" ]; then
  ng "\${T}/prompts/ が空でない（強いモデルが呼ばれた）"
fi

# 開発役は呼ばれていない
[ -e "${T}/calls" ] && ng "\${T}/calls がある（開発役が呼ばれた）"

# --dry-run でタスクを作っていない
if printf '%s\n' "${tasks}" | grep -qF 'session-start'; then
  ng "ls .kantoku/tasks/ に session-start を含む名前がある"
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: --no-model は検証待ちの session-start/s1-c3 を出して「判定: merge してよい」の行で検証待ちを確かめていないと言い、--dry-run は判定を出さずに検証待ちを出した。強いモデルも開発役も呼ばれず、タスクも作られなかった"
exit 0
