#!/usr/bin/env bash
# daihon-check: fix-verdict-unverified/s2-c1
# def-hash: sha256:97a96dce898b66c399ee02b2ea0513f211db63e21e6567b56346c4951bcaa050
# 見本の台本を一時フォルダに写し、s2-c1 が落ちていて s1-c1 が検証待ちの session-handoff を名指しして
# --no-model で kantoku fix を回す（開発役は fixed.txt を作るだけ）。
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
[ -d "${sample}" ] || { echo "Daihon/examples/sample-project が見つからない"; exit 77; }

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R "${src}" "${D}/w" || exit 1
cd "${D}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

SAMPLE_CLI_FULL=1 PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "${D}/out.txt"
code=$?
echo "exit=${code}"
cat "${D}/out.txt"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -eq 0 ] || ng "kantoku fix の終了コードが ${code}（0 のはず）"

last_line="$(awk 'NF { l = $0 } END { print l }' "${D}/out.txt")"
case "${last_line}" in
  "判定: merge してよい"*) ;;
  *) ng "最後の空でない行が「判定: merge してよい」で始まらない: ${last_line}" ;;
esac

exit "${fail}"
