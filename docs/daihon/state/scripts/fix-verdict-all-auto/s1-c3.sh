#!/usr/bin/env bash
# daihon-check: fix-verdict-all-auto/s1-c3
# def-hash: sha256:1da5e841e990287cfe1d792b87674f7eb0b7507699b567bcf9a2ce631ea91a5b
# 見本の台本を一時フォルダに写し、落ちているチェックが無く s1-c3 が検証待ちの session-start を名指しして
# kantoku fix を回す。偽の強いモデルは毎回、絶対パスを文字で書いた（検査に引っかかる）下書きを書いて passed と答える。
# 下書きは置かれず s1-c3 が確かめられないまま残るので、0 でない終了コードと「判定: merge しない … session-start/s1-c3」、
# 「確かめられなかった」の見出しの下の session-start/s1-c3 と「絶対パス」を含む行を確かめる。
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

# 偽の強いモデル: プロンプトを ${T}/prompts/ に残し、下書きの場所に見出し 2 行と、
# 偽物を作ったときの HOME の値をそのまま文字にした本文を書いて passed と答える
home_lit="${HOME}"
{
  cat <<'EOF'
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
EOF
  printf '    echo "set -euo pipefail; test -d '"'"'%s'"'"'; echo ok"; } > "${draft}"\n' "${home_lit}"
  cat <<'EOF'
fi
echo 'KANTOKU_VERIFY_RESULT: passed'
echo 'KANTOKU_VERIFY_SUMMARY: fake: 絶対パスを書いたスクリプトを書いた'
EOF
} > "${T}/fake-strong.sh"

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

outf="${D}/out.txt"
SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh ${T}/worker.sh" > "${outf}"
code=$?
echo "exit=${code}"
cat "${outf}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -ne 0 ] || ng "kantoku fix の終了コードが 0（0 でないはず）"

last_no="$(awk 'NF { n = NR } END { print n + 0 }' "${outf}")"
last_line=""
[ "${last_no}" -gt 0 ] && last_line="$(sed -n "${last_no}p" "${outf}")"
case "${last_line}" in
  "判定: merge しない"*) ;;
  *) ng "最後の空でない行が「判定: merge しない」で始まらない: ${last_line}" ;;
esac
case "${last_line}" in
  *"session-start/s1-c3"*) ;;
  *) ng "判定の行に session-start/s1-c3 がない: ${last_line}" ;;
esac

[ -e "${D}/w/daihon/state/scripts/session-start/s1-c3.sh" ] \
  && ng "daihon/state/scripts/session-start/s1-c3.sh がある（絶対パスの入った下書きが置かれた）"

# 判定の行より前の「確かめられなかった」を含む見出しの下に、session-start/s1-c3 と「絶対パス」をどちらも含む行がある
found="no"
if [ "${last_no}" -gt 1 ]; then
  found="$(head -n "$((last_no - 1))" "${outf}" | awk '
    index($0, "確かめられなかった") > 0 && index($0, "session-start/s1-c3") == 0 { h = 1; next }
    h && index($0, "session-start/s1-c3") > 0 && index($0, "絶対パス") > 0 { f = 1 }
    END { if (f) print "yes"; else print "no" }')"
fi
[ "${found}" = "yes" ] || ng "判定の行より前の「確かめられなかった」を含む見出しの下に、session-start/s1-c3 と「絶対パス」をどちらも含む行がない"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 下書きが置かれず s1-c3 が確かめられないまま残り、「判定: merge しない」で終わって理由に絶対パスが出た"
exit 0
