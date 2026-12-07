#!/usr/bin/env bash
# daihon-check: agent-context/s1-c1
# def-hash: sha256:62e0c068b9de8fba2a572a6e98ccf6c05ce882b2c06c36bddd41049ad9b4729a
# Daihon の見本 examples/v2 を一時フォルダに写し、
# `daihon context --scenario done-notify --for worker` の出力を確かめる。
set -u

if [ -d "${HOME}/Gekidan/.tools/bin" ]; then
  PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからないため、この環境では実行できない"
  exit 77
fi

# 見本の原本: リポジトリの Daihon/examples/v2 を優先し、なければ ~/Gekidan のもの
src=""
if [ -d "Daihon/examples/v2" ]; then
  src="$(pwd)/Daihon/examples/v2"
elif [ -d "${HOME}/Gekidan/Daihon/examples/v2" ]; then
  src="${HOME}/Gekidan/Daihon/examples/v2"
else
  echo "Daihon/examples/v2 が見つからないため、この環境では実行できない"
  exit 77
fi

if [ -d "${HOME}/Gekidan/.tmp" ]; then
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-agent-context-s1-c1.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

cp -R "${src}" "${d}/try-context" || { echo "NG: 見本を一時フォルダに写せない"; exit 1; }
cd "${d}/try-context" || { echo "NG: 一時フォルダに入れない"; exit 1; }

scen="daihon/scenarios/done-notify.md"
if [ ! -f "${scen}" ]; then
  echo "NG: 見本に ${scen} がない"
  exit 1
fi

out="${d}/out.txt"
daihon context --scenario done-notify --for worker >"${out}" 2>"${d}/err.txt"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon context が終了コード ${code} で終わった: $(head -n 3 "${d}/err.txt" | tr '\n' ' ')"
  exit 1
fi

fail=0
ng() { echo "NG: $*"; fail=1; }

grep -F -q '担当シナリオ: done-notify' "${out}" || ng "「担当シナリオ: done-notify」が出ない"
grep -E -q '優先度: *P[0-9]' "${out}" || ng "優先度が出ない"
grep -F -q 'ペルソナ:' "${out}" || ng "ペルソナが出ない"
grep -F -q '@solo-dev' "${out}" || ng "ペルソナ @solo-dev が出ない"
grep -F '状態:' "${out}" | grep -F -q '人の確認待ち' || ng "状態「人の確認待ち」が出ない"
grep -F -q 'プロジェクトの目的' "${out}" || ng "「プロジェクトの目的」が出ない"

# 概要: 見本の done-notify の概要の各行が出ている
grep -F -q '概要' "${out}" || ng "「概要」が出ない"
overview="$(awk '/^## 概要/{f=1; next} f && /^## /{exit} f && NF {print}' "${scen}")"
if [ -z "${overview}" ]; then
  ng "見本の done-notify に概要がない"
else
  while IFS= read -r line; do
    grep -F -q -- "${line}" "${out}" || ng "概要の行が出ない: ${line}"
  done <<EOF
${overview}
EOF
fi

# 要件 r1・r2
for r in r1 r2; do
  req="$(grep -E "^- ${r}: " "${scen}" | head -n 1)"
  if [ -z "${req}" ]; then
    ng "見本の done-notify に要件 ${r} がない"
    continue
  fi
  grep -F -q -- "${req}" "${out}" || ng "要件 ${r} が出ない: ${req}"
done

# 各チェックの操作と期待と状態（通過・未検証）
checks="$(grep -E '^- (\[[^]]*\] )+s[0-9]+-c[0-9]+: ' "${scen}" | sed -E 's/^- (\[[^]]*\] )+(s[0-9]+-c[0-9]+): (.*)$/\2	\3/')"
if [ -z "${checks}" ]; then
  ng "見本の done-notify にチェックがない"
fi
seen_pass=0
seen_pending=0
while IFS='	' read -r id text; do
  [ -n "${id}" ] || continue
  op="${text%% → *}"
  exp="${text#* → }"
  line="$(grep -E "(^|[^0-9a-z-])${id}: " "${out}" | head -n 1)"
  if [ -z "${line}" ]; then
    ng "チェック ${id} が出ない"
    continue
  fi
  case "${line}" in
    *"${op}"*) : ;;
    *) ng "チェック ${id} の操作が出ない: ${op}" ;;
  esac
  case "${line}" in
    *"${exp}"*) : ;;
    *) ng "チェック ${id} の期待が出ない: ${exp}" ;;
  esac
  case "${line}" in
    *"通過") seen_pass=1 ;;
    *"未検証") seen_pending=1 ;;
    *) ng "チェック ${id} の状態（通過・未検証）が出ない: ${line}" ;;
  esac
done <<EOF
${checks}
EOF
[ "${seen_pass}" -eq 1 ] || ng "状態「通過」のチェックが出ない"
[ "${seen_pending}" -eq 1 ] || ng "状態「未検証」のチェックが出ない"

# 最後に、作業エージェントは台本ディレクトリに書き込まないという決まり
last="$(awk 'NF {l=$0} END {print l}' "${out}")"
case "${last}" in
  *"作業エージェントは台本ディレクトリに書き込まない"*) : ;;
  *) ng "最後の行に、作業エージェントは台本ディレクトリに書き込まないという決まりが出ない: ${last}" ;;
esac

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
