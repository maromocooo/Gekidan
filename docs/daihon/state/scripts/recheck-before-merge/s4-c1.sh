#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s4-c1
# def-hash: sha256:b9314ea19b0b6280e8b5af24e2e1ce84e2fd125afa0214917e5682a5d3957b9f
# 見本の台本（Daihon/examples/v2）の写しで、commit の前に準備 H（session-handoff/s1-c1 を
# 定義・記録・再実行用スクリプトから除く）をしてから、list だけ何も出さない偽物の sample-cli を置き、
# 見張りで session-start/s1-c2 を落ちた記録にしてから session-handoff の修正ループを回す。
# 「merge してよい」・前から落ちていたチェック・順番待ちに入れたことを確かめる。
set -u

ROOT="${PWD}"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku git jq awk grep; do
  command -v "${c}" >/dev/null 2>&1 || { echo "必要な道具がない: ${c}"; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "見本の台本がない"; exit 77; }
SAMPLE="${ROOT}/Daihon/examples/sample-project"
[ -x "${SAMPLE}/sample-cli" ] || { echo "見本の試験台がない"; exit 77; }

d="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s4c1.XXXXXX")" || exit 77
trap 'rm -rf "${d}"' EXIT

OUT="${d}/out.txt"
fail() {
  echo "NG: $*"
  echo "--- 見張りの出力 ---"; cat "${d}/watch.txt" 2>/dev/null
  echo "--- kantoku fix の出力 ---"; cat "${OUT}" 2>/dev/null
  exit 1
}

cp -R "${ROOT}/Daihon/examples/v2" "${d}/w" || exit 77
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
  || fail "準備 H ができない"

git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base \
  || fail "写しを commit できない"

# list だけ何も出さない偽物の sample-cli を、修正ループの前から置いておく
mkdir -p bin || exit 77
printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/sample-cli" "$@"\n' "${SAMPLE}" > bin/sample-cli || exit 77
chmod +x bin/sample-cli || exit 77

# 見張りで session-start/s1-c2 を落ちた記録にする（準備）
PATH="${PWD}/bin:${SAMPLE}:${PATH}" \
  kantoku watch --root . --once --scenario session-start --no-model --force >"${d}/watch.txt" 2>&1
st=$(jq -r '.checks["s1-c2"].result.state // empty' daihon/state/scenarios/session-start.json 2>/dev/null)
[ "${st}" = "failed" ] || fail "見張りで session-start/s1-c2 が落ちた記録にならない（${st}）"

SAMPLE_CLI_FULL=1 PATH="${PWD}/bin:${SAMPLE}:${PATH}" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker 'cmd:touch fixed.txt' >"${OUT}" 2>&1
rc=$?

# 終了コード 0
[ "${rc}" -eq 0 ] || fail "kantoku fix の終了コードが 0 でない（${rc}）"

# 最後に「merge してよい」
last=$(grep -v '^[[:space:]]*$' "${OUT}" | tail -1)
case "${last}" in
  *'merge してよい'*) ;;
  *) fail "最後の行が「merge してよい」でない: ${last}" ;;
esac

# 途中経過の行（「│」で始まる行）を除いた、まとめの部分
SUMMARY="${d}/summary.txt"
grep -v '^[[:space:]]*│' "${OUT}" >"${SUMMARY}"

# 指定の見出しの下（字下げされた「- 」の行）を取り出す
section() {
  awk -v h="$1" '
    index($0, h) { on = 1; next }
    on && /^[[:space:]]+- / { print; next }
    on { exit }
  ' "${SUMMARY}"
}

# 「前から落ちていたチェック」に session-start/s1-c2 が理由の 1 行つきで出る
section '前から落ちていたチェック' | grep -Eq 'session-start/s1-c2[:：][[:space:]]*[^[:space:]]' \
  || fail "「前から落ちていたチェック」に session-start/s1-c2 が理由つきで出ない"

# 修正ループの順番待ちに session-start（s1-c2）を入れたことが出る
grep '順番待ち' "${OUT}" | grep 'session-start' | grep 's1-c2' | grep -q '入れ' \
  || fail "修正ループの順番待ちに session-start（s1-c2）を入れたことが出ない"

echo "通った: merge してよい（終了コード 0）。前から落ちていたチェックに session-start/s1-c2 が理由つきで出て、順番待ちに session-start（s1-c2）を入れたと出た"
exit 0
