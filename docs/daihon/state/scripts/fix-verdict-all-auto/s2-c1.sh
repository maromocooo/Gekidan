#!/usr/bin/env bash
# daihon-check: fix-verdict-all-auto/s2-c1
# def-hash: sha256:92b1dcb0500a75b59806ffaeb45f7e870b5385a65bb1a4f271606b0ac5824112
# 見本の台本を一時フォルダに写し、session-handoff のいつもの検証待ち s1-c1 を定義・記録・再実行用スクリプトから
# 除いてから（準備 H）、s1-c1 と同じ修正ループを回す。session-handoff に残る自動のチェックが全部通れば、
# 今までどおり exit=0 で「判定: merge してよい」で終わり、出力に session-handoff/s1-c1 が出ないかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

ROOT="$(pwd)"
src="${ROOT}/Daihon/examples/v2"
sample="${ROOT}/Daihon/examples/sample-project"
for c in kantoku git jq awk; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない"; exit 77; }
done
[ -d "${src}" ] || { echo "Daihon/examples/v2 が見つからない"; exit 77; }
[ -x "${sample}/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; }

D="$(mktemp -d)"
H="$(mktemp -d)"
trap 'rm -rf "${D}" "${H}"' EXIT

cp -R "${src}" "${D}/w" || exit 1
cd "${D}/w" || exit 1

# 準備 H: session-handoff/s1-c1 を写しの定義・記録・再実行用スクリプトから除く
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" \
  && cp "${H}/sh.md" daihon/scenarios/session-handoff.md \
  && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" \
  && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json \
  && rm -f daihon/state/scripts/session-handoff/s1-c1.sh \
  || { echo "NG: 準備 H に失敗した"; exit 1; }

git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: git の準備に失敗した"; exit 1; }

outf="${D}/out.txt"
SAMPLE_CLI_FULL=1 PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "${outf}"
code=$?
echo "exit=${code}"
cat "${outf}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -eq 0 ] || ng "kantoku fix の終了コードが ${code}（0 のはず）"

last_line="$(awk 'NF { l = $0 } END { print l }' "${outf}")"
case "${last_line}" in
  "判定: merge してよい"*) ;;
  *) ng "最後の空でない行が「判定: merge してよい」で始まらない: ${last_line}" ;;
esac

if grep -qF "session-handoff/s1-c1" "${outf}"; then
  ng "標準出力に session-handoff/s1-c1 がある"
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 自動のチェックが全部通り、exit=0 で「判定: merge してよい」で終わった"
exit 0
