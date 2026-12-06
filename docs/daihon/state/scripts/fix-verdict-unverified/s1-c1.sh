#!/usr/bin/env bash
# daihon-check: fix-verdict-unverified/s1-c1
# def-hash: sha256:40cd4e9a1e7de599bdb167924b993b1a01cfcc0214f9a5b34c540f3575658969
# 見本の台本を一時フォルダに写し、落ちているチェックが無く s1-c3 が検証待ちの session-start を名指しして
# --no-model で kantoku fix を回す。判定が「merge しない」（検証待ち・確かめていない・session-start/s1-c3）で、
# 終了コードが 0 でなく、直前の行に --no-model の無い打ち直しの一手が出て、開発役が呼ばれないかを確かめる。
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

SAMPLE_CLI_FULL=1 PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-start --yes --no-model --max-retries 1 --worker "cmd:sh ${D}/worker.sh" > "${D}/out.txt"
code=$?
echo "exit=${code}"
cat "${D}/out.txt"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -ne 0 ] || ng "kantoku fix の終了コードが 0（0 でないはず）"

# 最後の空でない行と、その直前の空でない行
last_no="$(awk 'NF { p = n; n = NR } END { print n + 0 }' "${D}/out.txt")"
prev_no="$(awk 'NF { p = n; n = NR } END { print p + 0 }' "${D}/out.txt")"
last_line=""
prev_line=""
[ "${last_no}" -gt 0 ] && last_line="$(sed -n "${last_no}p" "${D}/out.txt")"
[ "${prev_no}" -gt 0 ] && prev_line="$(sed -n "${prev_no}p" "${D}/out.txt")"

case "${last_line}" in
  "判定: merge しない"*) ;;
  *) ng "最後の空でない行が「判定: merge しない」で始まらない: ${last_line}" ;;
esac
for w in '検証待ち' '確かめていない' 'session-start/s1-c3'; do
  case "${last_line}" in
    *"${w}"*) ;;
    *) ng "判定の行に「${w}」がない: ${last_line}" ;;
  esac
done

case "${prev_line}" in
  *"kantoku fix --scenario session-start --yes"*) ;;
  *) ng "判定の直前の空でない行に「kantoku fix --scenario session-start --yes」がない: ${prev_line}" ;;
esac
case "${prev_line}" in
  *"--no-model"*) ng "判定の直前の空でない行に --no-model がある: ${prev_line}" ;;
  *) ;;
esac

# 開発役は呼ばれていない
[ -e "${D}/calls" ] && ng "\${D}/calls がある（開発役が呼ばれた）"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 検証待ちの s1-c3 を確かめないまま「判定: merge しない」で終わり、打ち直しの一手が出て、開発役は呼ばれなかった"
exit 0
