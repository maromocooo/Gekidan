#!/usr/bin/env bash
# daihon-check: fix-verdict-all-auto/s1-c2
# def-hash: sha256:c6e9e00a2aa88ad60173f674f36c5816a50bbdff1ac767510829a480cf51ce60
# s1-c1 と同じ準備（見本の台本を一時フォルダに写して commit）で、session-handoff を名指しして
# モデルなし・開発役 touch fixed.txt の kantoku fix を --json 付きで回す。
# 終了コードが 0 でないこと、merge が blocked・rechecked が true、merge_reason と unverified[].check に
# session-handoff/s1-c1 があることを確かめる。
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

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R "${src}" "${D}/w" || exit 1
cd "${D}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

outf="${D}/out.json"
SAMPLE_CLI_FULL=1 PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "${outf}"
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -ne 0 ] || ng "kantoku fix の終了コードが 0（0 でないはず）"

j1="$(jq -c '{merge, rechecked}' "${outf}" 2>&1)"
echo "jq1: ${j1}"
[ "${j1}" = '{"merge":"blocked","rechecked":true}' ] || ng "jq -c '{merge, rechecked}' の出力が {\"merge\":\"blocked\",\"rechecked\":true} でない: ${j1}"

j2="$(jq -r '.merge_reason' "${outf}" 2>&1)"
echo "jq2: ${j2}"
case "${j2}" in
  *"session-handoff/s1-c1"*) ;;
  *) ng "merge_reason に session-handoff/s1-c1 がない: ${j2}" ;;
esac

j3="$(jq -r '.unverified[].check' "${outf}" 2>&1)"
echo "jq3: ${j3}"
if ! printf '%s\n' "${j3}" | grep -F -q "session-handoff/s1-c1"; then
  ng "unverified[].check の出力の行に session-handoff/s1-c1 がない: ${j3}"
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: --json の出力で merge が blocked になり、merge_reason と unverified に session-handoff/s1-c1 が出た"
exit 0
