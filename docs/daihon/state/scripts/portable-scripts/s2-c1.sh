#!/usr/bin/env bash
# daihon-check: portable-scripts/s2-c1
# def-hash: sha256:269d188f72913eb447df597fc8d0fc22fc21b0c3d02ab4299dbc4171781a4c3e
# 操作: docs/daihon/state/scripts の再実行用スクリプトと、docs/daihon/scenarios の詳細のうち
#       チェックの行（行頭が `- [auto]` か `- [manual`）だけで `textutil` を探す。
#       portable-scripts と own-scripts-no-mac-tools の詳細とスクリプトは除く。
# 期待: 当たる所が 1 つも無い。
set -u

scen_dir="docs/daihon/scenarios"
script_dir="docs/daihon/state/scripts"
if [ ! -d "${scen_dir}" ] || [ ! -d "${script_dir}" ]; then
  echo "NG: ${scen_dir} か ${script_dir} が見つからない（リポジトリのルートで動いていない）"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
hits="${d}/hits.txt"
: > "${hits}"

# 詳細のチェックの行
for f in "${scen_dir}"/*.md; do
  [ -f "${f}" ] || continue
  base="$(basename "${f}" .md)"
  case "${base}" in
    portable-scripts|own-scripts-no-mac-tools) continue ;;
  esac
  awk -v file="${f}" '
    (index($0, "- [auto]") == 1 || index($0, "- [manual") == 1) && index($0, "textutil") > 0 {
      print file ":" NR ": " $0
    }' "${f}" >> "${hits}"
done

# 再実行用スクリプト
find "${script_dir}" -type f \
  ! -path "${script_dir}/portable-scripts/*" \
  ! -path "${script_dir}/own-scripts-no-mac-tools/*" \
  -exec grep -Hn 'textutil' {} + >> "${hits}" 2>/dev/null

n="$(wc -l < "${hits}" | tr -d ' ')"
if [ "${n}" -ne 0 ]; then
  head -n 20 "${hits}" >&2
  first="$(head -n 1 "${hits}" | cut -c1-200)"
  echo "NG: textutil が ${n} か所に残っている（最初: ${first}）"
  exit 1
fi

echo "OK: チェックの行にも再実行用スクリプトにも textutil は無い"
exit 0
