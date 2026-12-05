#!/usr/bin/env bash
# daihon-check: fix-verify-pending/s1-c1
# def-hash: sha256:c85f632964e2a81993e86ff5a24001100f6eca1e656ec81555c3d0983be737cd
# 見本の台本を一時フォルダに写し、落ちているチェックが無く s1-c3 が検証待ちの session-start を名指しして
# kantoku fix を回す。偽の強いモデル（既定は passed）で検証待ちを先に確かめ、開発役を呼ばずに
# 「判定: merge してよい」で終わるかを確かめる。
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

w="${d}/try-fixpending1"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

outf="${d}/try-fixpending1-out.txt"
SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh ${T}/worker.sh" > "${outf}"
code=$?
cat "${outf}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -eq 0 ] || ng "kantoku fix の終了コードが ${code}（0 のはず）"

# 最後の空でない行が「判定: merge してよい」で始まる
last_no="$(awk 'NF { n = NR } END { print n + 0 }' "${outf}")"
last_line=""
[ "${last_no}" -gt 0 ] && last_line="$(sed -n "${last_no}p" "${outf}")"
case "${last_line}" in
  "判定: merge してよい"*) ;;
  *) ng "最後の空でない行が「判定: merge してよい」で始まらない: ${last_line}" ;;
esac

# それより前に「検証待ち」と「session-start/s1-c3」をどちらも含む行がある
if [ "${last_no}" -gt 1 ]; then
  head -n "$((last_no - 1))" "${outf}" | grep -F '検証待ち' | grep -qF 'session-start/s1-c3' \
    || ng "判定の行より前に「検証待ち」と session-start/s1-c3 をどちらも含む行がない"
else
  ng "判定の行より前に「検証待ち」と session-start/s1-c3 をどちらも含む行がない"
fi

# 「落ちている auto のチェックはありません」が無い
if grep -qF '落ちている auto のチェックはありません' "${outf}"; then
  ng "標準出力に「落ちている auto のチェックはありません」がある"
fi

# 強いモデルに s1-c3 のプロンプトが渡った
if [ -d "${T}/prompts" ] && grep -lF 'チェック s1-c3:' "${T}/prompts"/* >/dev/null 2>&1; then
  :
else
  ng "\${T}/prompts/ に「チェック s1-c3:」を含むファイルがない（強いモデルで確かめていない）"
fi

# 開発役は呼ばれていない
[ -e "${T}/calls" ] && ng "\${T}/calls がある（開発役が呼ばれた）"

# s1-c3 の記録が passed
st="$(jq -r '.checks["s1-c3"].result.state' daihon/state/scenarios/session-start.json 2>/dev/null)"
[ "${st}" = "passed" ] || ng "session-start の s1-c3 の記録が passed でない（${st}）"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 検証待ちの s1-c3 を強いモデルで先に確かめ、開発役を呼ばずに「判定: merge してよい」で終わった"
exit 0
