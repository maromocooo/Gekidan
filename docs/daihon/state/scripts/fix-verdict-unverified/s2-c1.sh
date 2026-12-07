#!/usr/bin/env bash
# daihon-check: fix-verdict-unverified/s2-c1
# def-hash: sha256:93540fccf97cb5060960741637126226abb9699b318378257cb489e51dde210f
# 見本の台本を一時フォルダに写し、commit の前に準備 H（fix-verdict-all-auto の s2-c1）で
# session-handoff/s1-c1 を定義・記録・再実行用スクリプトから除いてから、
# s2-c1 が落ちている session-handoff を名指しして --no-model で kantoku fix を回す。
# 終了コードが 0 で、最後の空でない行が「判定: merge してよい」で始まるかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

ROOT="$(pwd)"
src="${ROOT}/Daihon/examples/v2"
sample="${ROOT}/Daihon/examples/sample-project"
for c in kantoku git jq awk; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない"; exit 77; }
done
[ -d "${src}" ] || { echo "Daihon/examples/v2 が見つからない"; exit 77; }
[ -d "${sample}" ] || { echo "Daihon/examples/sample-project が見つからない"; exit 77; }

D="$(mktemp -d)"
H="$(mktemp -d)"
trap 'rm -rf "${D}" "${H}"' EXIT

cp -R "${src}" "${D}/w" || exit 1
cd "${D}/w" || exit 1

# 準備 H: session-handoff/s1-c1 を写しから除く
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" \
  && cp "${H}/sh.md" daihon/scenarios/session-handoff.md \
  && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" \
  && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json \
  && rm -f daihon/state/scripts/session-handoff/s1-c1.sh \
  || { echo "NG: 準備 H に失敗した"; exit 1; }

git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 写しの commit に失敗した"; exit 1; }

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
