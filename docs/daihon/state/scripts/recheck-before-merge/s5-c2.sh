#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s5-c2
# def-hash: sha256:add0da0697d1c12568ff0ce6a563bfe939f576ec5a970b75b22cc9f5fe8420f8
# 見本の台本（Daihon/examples/v2）の写しで、commit の前に準備 H（session-handoff/s1-c1 を
# 定義・記録・再実行用スクリプトから除く）をしてから、見張りが初めて `sample-cli list` を
# 呼んだときに人の確認 done-notify/s2-c2 に「落ちた」を記録する偽物を置いて修正ループを
# --json で回し、終了コード 0・newly_failed が空・human_recorded に done-notify/s2-c2 を確かめる。
set -u

ROOT="${PWD}"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in daihon kantoku git jq awk grep; do
  command -v "${c}" >/dev/null 2>&1 || { echo "必要な道具がない: ${c}"; exit 77; }
done
SRC="${ROOT}/Daihon/examples/v2"
SAMPLE="${ROOT}/Daihon/examples/sample-project"
[ -d "${SRC}" ] || { echo "見本の台本 Daihon/examples/v2 がない"; exit 77; }
[ -x "${SAMPLE}/sample-cli" ] || { echo "見本の試験台 sample-cli がない"; exit 77; }

d="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s5c2.XXXXXX")" || exit 77
trap 'rm -rf "${d}"' EXIT

FIX="${d}/fix.json"
ERR="${d}/err.txt"
show() {
  echo "--- fix.json（needs_model を除く） ---"
  jq 'del(.needs_model)' "${FIX}" 2>/dev/null || cat "${FIX}" 2>/dev/null
  echo "--- 標準エラー（末尾） ---"
  tail -n 20 "${ERR}" 2>/dev/null
}
die() { echo "NG: $*"; show; exit 1; }

# s5-c1 と同じ偽物: 1 回目の `list` のときだけ done-notify/s2-c2 に人の「落ちた」を記録してから本物に渡す
TOOLS="${d}/tools"
mkdir -p "${TOOLS}" || exit 77
printf '%s\n' '#!/bin/sh' \
  'if [ "$1" = list ] && [ ! -f "$TRY_ROOT/human-marked" ]; then touch "$TRY_ROOT/human-marked"; (cd "$TRY_ROOT" && daihon check done-notify s2-c2 --fail --reason "本文の文字が小さい" > /dev/null 2>&1); fi' \
  "exec \"${SAMPLE}/sample-cli\" \"\$@\"" > "${TOOLS}/sample-cli-human" || exit 77
chmod +x "${TOOLS}/sample-cli-human" || exit 77

cp -R "${SRC}" "${d}/w" || exit 77
cd "${d}/w" || exit 77

# 準備 H（fix-verdict-all-auto の s2-c1）: commit の前に session-handoff/s1-c1 を除く
H="${d}/h"
mkdir -p "${H}" || exit 77
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' \
  daihon/scenarios/session-handoff.md > "${H}/sh.md" \
  && cp "${H}/sh.md" daihon/scenarios/session-handoff.md \
  && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" \
  && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json \
  && rm -f daihon/state/scripts/session-handoff/s1-c1.sh \
  || die "準備 H ができない"
rm -rf "${H}"

git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base \
  || die "写しを commit できない"
mkdir -p bin && cp "${TOOLS}/sample-cli-human" bin/sample-cli || die "偽物の sample-cli を置けない"

TRY_ROOT="${PWD}" SAMPLE_CLI_FULL=1 PATH="${PWD}/bin:${SAMPLE}:${PATH}" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker 'cmd:touch fixed.txt' --json > "${FIX}" 2> "${ERR}"
code=$?

[ "${code}" -eq 0 ] || die "kantoku fix の終了コードが 0 でない（${code}）"
jq -e . "${FIX}" > /dev/null 2>&1 || die "fix.json が JSON として読めない"

# 文字列でも {id: ...} / {scenario, check} の形でも id を取り出す
ids() {
  jq -r --arg k "$1" '.[$k] // [] | .[] | if type == "object" then (.id // ((.scenario // "") + "/" + (.check // ""))) else . end' "${FIX}"
}

# newly_failed が空
jq -e '.newly_failed | type == "array" and length == 0' "${FIX}" > /dev/null \
  || die "newly_failed が空でない: $(jq -c '.newly_failed' "${FIX}")"

# human_recorded に done-notify/s2-c2 がある
jq -e '.human_recorded | type == "array"' "${FIX}" > /dev/null \
  || die "human_recorded が配列で出ていない: $(jq -c '.human_recorded' "${FIX}")"
ids human_recorded | grep -Fxq "done-notify/s2-c2" \
  || die "human_recorded に done-notify/s2-c2 がない: $(jq -c '.human_recorded' "${FIX}")"

echo "通った: 終了コード 0、newly_failed は空、human_recorded に done-notify/s2-c2"
exit 0
