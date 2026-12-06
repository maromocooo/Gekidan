#!/usr/bin/env bash
# daihon-check: fix-verdict-unverified/s1-c2
# def-hash: sha256:6e7dd8d5ff376032684544bbe274f942444182fdf2ff295958beb9cb7fe6c301
# 見本の台本を一時フォルダに写し、落ちているチェックが無く s1-c3 が検証待ちの session-start を名指しして、
# --no-model を付けずに KANTOKU_STRONG_MODEL=none（強いモデルを設定していない）で kantoku fix --json を回す。
# 終了コードが 0 でなく、merge が blocked・rechecked が true で、merge_reason に 検証待ち と session-start/s1-c3 があるかを確かめる。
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

SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" \
  kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh ${D}/worker.sh" --json > "${D}/out.json"
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -ne 0 ] || ng "kantoku fix の終了コードが 0（0 でないはず）"

summary="$(jq -c '{merge, rechecked}' "${D}/out.json" 2>&1)"
reason="$(jq -r '.merge_reason' "${D}/out.json" 2>&1)"
echo "${summary}"
echo "${reason}"

[ "${summary}" = '{"merge":"blocked","rechecked":true}' ] \
  || ng "jq -c '{merge, rechecked}' の出力が {\"merge\":\"blocked\",\"rechecked\":true} でない: ${summary}"
for w in '検証待ち' 'session-start/s1-c3'; do
  case "${reason}" in
    *"${w}"*) ;;
    *) ng "merge_reason に「${w}」がない: ${reason}" ;;
  esac
done

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 強いモデルを設定していない修正ループは merge が blocked で、merge_reason に検証待ちの session-start/s1-c3 が出た"
exit 0
