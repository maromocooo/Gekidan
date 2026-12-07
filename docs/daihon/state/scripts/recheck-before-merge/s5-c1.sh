#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s5-c1
# def-hash: sha256:021c575fdab95e26b71c7d6b55a5f8285f3c187b56a624d3a098c888388ebb96
# 見本の台本（Daihon/examples/v2）の写しで、commit の前に準備 H（session-handoff/s1-c1 を
# 定義・記録・再実行用スクリプトから除く）をしてから、修正ループの見張りが初めて
# `sample-cli list` を呼んだときに人の確認 done-notify/s2-c2 に「落ちた」の記録が付く形で
# 修正ループを回し、merge を止めず「修正ループのあいだに人が記録したもの」に出ることを確かめる。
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

d="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s5c1.XXXXXX")" || exit 77
trap 'rm -rf "${d}"' EXIT

OUT="${d}/out.txt"
fail=0
ng() { echo "NG: $*"; fail=1; }
die() { echo "NG: $*"; echo "--- kantoku fix の出力 ---"; cat "${OUT}" 2>/dev/null; exit 1; }

# 1 回目の `list` のときだけ、人の確認 done-notify/s2-c2 に「落ちた」を記録してから本物に渡す偽物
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
  --worker 'cmd:touch fixed.txt' > "${OUT}" 2>&1
code=$?

BY="$(jq -r '.checks["s2-c2"].result.by' daihon/state/scenarios/done-notify.json 2>&1)"

# 見出しの行と、それより深く字下げされた続きの行を、その欄として取り出す
section() {
  awk -v h="$1" '
    function indent(s) { match(s, /^[ \t]*/); return RLENGTH }
    on && NF && indent($0) <= lvl { on = 0 }
    !on && index($0, h) { on = 1; lvl = indent($0); print; next }
    on { print }
  ' "${OUT}"
}

# 終了コード 0
[ "${code}" -eq 0 ] || ng "kantoku fix の終了コードが 0 でない（${code}）"

# 最後に「merge してよい」
last="$(grep -v '^[[:space:]]*$' "${OUT}" | tail -n 1)"
printf '%s\n' "${last}" | grep -q 'merge してよい' || ng "最後の行に「merge してよい」がない: ${last}"

# 「修正ループのあいだに落ちるようになったチェック」は無し
newly="$(section '修正ループのあいだに落ちるようになったチェック')"
if [ -z "${newly}" ]; then
  ng "「修正ループのあいだに落ちるようになったチェック」が出ていない"
else
  printf '%s\n' "${newly}" | grep -q '無し' || ng "「修正ループのあいだに落ちるようになったチェック」が無しではない"
fi

# 「修正ループのあいだに人が記録したもの」に done-notify/s2-c2 が理由つきで出る
human="$(section '修正ループのあいだに人が記録したもの')"
if [ -z "${human}" ]; then
  ng "「修正ループのあいだに人が記録したもの」が出ていない"
else
  printf '%s\n' "${human}" | grep 'done-notify/s2-c2' | grep -q '本文の文字が小さい' \
    || ng "「修正ループのあいだに人が記録したもの」に done-notify/s2-c2（本文の文字が小さい）がない"
fi

# done-notify/s2-c2 は「前から落ちていたチェック」に出ない
already="$(section '前から落ちていたチェック')"
if printf '%s\n' "${already}" | grep -q 'done-notify/s2-c2'; then
  ng "done-notify/s2-c2 が「前から落ちていたチェック」に出ている"
fi

# jq は human
[ "${BY}" = human ] || ng "done-notify/s2-c2 の記録の by が human でない（${BY}）"

if [ "${fail}" -ne 0 ]; then
  echo "--- kantoku fix の出力 ---"
  cat "${OUT}"
  exit 1
fi
echo "通った: merge してよい（新しい落ちは無し、人が記録したもの done-notify/s2-c2「本文の文字が小さい」、by=human）"
exit 0
