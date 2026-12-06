#!/usr/bin/env bash
# daihon-check: fix-verdict-unverified/s1-c3
# def-hash: sha256:bc4600f31e7e6ddbf8652f8c327e83b264784c4a65281031aeb24b0294f9fb2f
# 見本の台本を一時フォルダに写し、SAMPLE_CLI_FULL=1 を付けずに（session-handoff/s2-c1 が前から落ちている）
# session-start を名指しして --no-model で kantoku fix を回し、そのあと kantoku fix --queue を見る。
# 判定の行が「判定: merge しない」で始まり「検証待ち」があって「落ちるようになった」が無いこと、
# それより前に「前から落ちていた」と session-handoff/s2-c1 を含む行があること、順番待ちに session-handoff があることを確かめる。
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

# 偽の開発役: 呼ばれるたびに ${D}/calls に 1 行足し、何も変えない
cat > "${D}/worker.sh" <<'EOF'
#!/bin/sh
D_DIR=$(cd "$(dirname "$0")" && pwd)
cat >/dev/null
echo called >> "${D_DIR}/calls"
echo 'KANTOKU_SUMMARY: 何も変えていない'
EOF

cp -R "${src}" "${D}/w" || exit 1
cd "${D}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-start --yes --no-model --max-retries 1 --worker "cmd:sh ${D}/worker.sh" > "${D}/out.txt"
code=$?
echo "exit=${code}"
cat "${D}/out.txt"

kantoku fix --queue > "${D}/queue.txt" 2>&1
echo "queue-exit=$?"
cat "${D}/queue.txt"

fail=0
ng() { echo "NG: $1"; fail=1; }

# 最後の空でない行
last_no="$(awk 'NF { n = NR } END { print n + 0 }' "${D}/out.txt")"
last_line=""
[ "${last_no}" -gt 0 ] && last_line="$(sed -n "${last_no}p" "${D}/out.txt")"

case "${last_line}" in
  "判定: merge しない"*) ;;
  *) ng "最後の空でない行が「判定: merge しない」で始まらない: ${last_line}" ;;
esac
case "${last_line}" in
  *"検証待ち"*) ;;
  *) ng "判定の行に「検証待ち」がない: ${last_line}" ;;
esac
case "${last_line}" in
  *"落ちるようになった"*) ng "判定の行に「落ちるようになった」がある: ${last_line}" ;;
  *) ;;
esac

# 判定の行より前に「前から落ちていた」と session-handoff/s2-c1 をどちらも含む行
found=0
if [ "${last_no}" -gt 1 ]; then
  head -n "$((last_no - 1))" "${D}/out.txt" | grep -F '前から落ちていた' | grep -qF 'session-handoff/s2-c1' && found=1
fi
[ "${found}" -eq 1 ] || ng "判定の行より前に「前から落ちていた」と session-handoff/s2-c1 をどちらも含む行がない"

grep -qF 'session-handoff' "${D}/queue.txt" || ng "kantoku fix --queue の出力に session-handoff がない"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 判定は検証待ちの merge しないで、前から落ちていた session-handoff/s2-c1 が出て順番待ちに入った"
exit 0
