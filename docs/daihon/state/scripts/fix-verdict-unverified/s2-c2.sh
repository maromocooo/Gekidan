#!/usr/bin/env bash
# daihon-check: fix-verdict-unverified/s2-c2
# def-hash: sha256:486b9b7a4464898c9a9b855b2f0bc7883b25299450f42fce646377ff8de2859a
# 見本の台本を一時フォルダに写し、落ちているチェックが無く s1-c3 が検証待ちの session-start を名指しして、
# 強いモデルが使える打ち方（偽の強いモデル。既定の FAKE_MODE で passed）で kantoku fix を回す。
# 終了コードが 0 で、最後の空でない行が「判定: merge してよい」で始まるかを確かめる。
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

T="$(mktemp -d)"
D="$(mktemp -d)"
trap 'rm -rf "${T}" "${D}"' EXIT

# 偽の強いモデル（fix-verify-pending の s1-c1 と同じ）: プロンプトを ${T}/prompts/ に残し、
# 下書きの場所に見出し 2 行と本文を書く。既定の FAKE_MODE では本文 echo ok で passed を出す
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

cp -R "${src}" "${D}/w" || exit 1
cd "${D}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh ${T}/worker.sh" > "${D}/out.txt"
code=$?
echo "exit=${code}"
cat "${D}/out.txt"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -eq 0 ] || ng "kantoku fix の終了コードが ${code}（0 のはず）"

last_no="$(awk 'NF { n = NR } END { print n + 0 }' "${D}/out.txt")"
last_line=""
[ "${last_no}" -gt 0 ] && last_line="$(sed -n "${last_no}p" "${D}/out.txt")"
case "${last_line}" in
  "判定: merge してよい"*) ;;
  *) ng "最後の空でない行が「判定: merge してよい」で始まらない: ${last_line}" ;;
esac

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 強いモデルが使える打ち方で、終了コード 0 で「判定: merge してよい」で終わった"
exit 0
