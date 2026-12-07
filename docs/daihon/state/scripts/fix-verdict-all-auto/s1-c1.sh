#!/usr/bin/env bash
# daihon-check: fix-verdict-all-auto/s1-c1
# def-hash: sha256:fad70d248233d2fbfa900c697b7d361c71515b016cea481269e6bea15058e5da
# 見本の台本を一時フォルダに写し、s2-c1 が落ちていて s1-c1 が定義の変わった検証待ちの session-handoff を
# 名指しして、モデルなし・開発役 touch fixed.txt で kantoku fix を回す。s1-c1 が確かめられないまま残るので、
# 0 でない終了コードと「判定: merge しない（検証待ち … session-handoff/s1-c1）」で終わるかを確かめる。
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

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R "${src}" "${D}/w" || exit 1
cd "${D}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

outf="${D}/out.txt"
SAMPLE_CLI_FULL=1 PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "${outf}"
code=$?
echo "exit=${code}"
cat "${outf}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -ne 0 ] || ng "kantoku fix の終了コードが 0（0 でないはず）"

[ -e "${D}/w/fixed.txt" ] || ng "作業中のフォルダに fixed.txt がない（開発役が呼ばれていない）"

# 最後の空でない行と、その直前の空でない行
last_no="$(awk 'NF { p = n; n = NR } END { print n + 0 }' "${outf}")"
prev_no="$(awk 'NF { p = n; n = NR } END { print p + 0 }' "${outf}")"
last_line=""
prev_line=""
[ "${last_no}" -gt 0 ] && last_line="$(sed -n "${last_no}p" "${outf}")"
[ "${prev_no}" -gt 0 ] && prev_line="$(sed -n "${prev_no}p" "${outf}")"

case "${last_line}" in
  "判定: merge しない"*) ;;
  *) ng "最後の空でない行が「判定: merge しない」で始まらない: ${last_line}" ;;
esac
case "${last_line}" in
  *"検証待ち"*) ;;
  *) ng "判定の行に「検証待ち」がない: ${last_line}" ;;
esac
case "${last_line}" in
  *"session-handoff/s1-c1"*) ;;
  *) ng "判定の行に session-handoff/s1-c1 がない: ${last_line}" ;;
esac
case "${prev_line}" in
  *"kantoku fix --scenario session-handoff"*) ;;
  *) ng "判定の直前の空でない行に「kantoku fix --scenario session-handoff」がない: ${prev_line}" ;;
esac

# 判定の行より前に「確かめられなかった」を含む見出しの行と、その下に session-handoff/s1-c1 を含む行がある
found="no"
if [ "${last_no}" -gt 1 ]; then
  found="$(head -n "$((last_no - 1))" "${outf}" | awk '
    index($0, "確かめられなかった") > 0 && index($0, "session-handoff/s1-c1") == 0 { h = 1; next }
    h && index($0, "session-handoff/s1-c1") > 0 { f = 1 }
    END { if (f) print "yes"; else print "no" }')"
fi
[ "${found}" = "yes" ] || ng "判定の行より前に「確かめられなかった」を含む見出しの行と、その下の session-handoff/s1-c1 を含む行がない"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 開発役が直した回でも s1-c1 が確かめられないまま残り、「判定: merge しない」で終わった"
exit 0
