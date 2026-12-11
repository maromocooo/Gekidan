#!/usr/bin/env bash
# daihon-check: fix-tool-unknown-blocks/s2-c1
# def-hash: sha256:7a5ed7680bb1078650816a8ed1fbf7843b90c3d8209222a423d5d0bf3377a0c8
# 見本の写し（道具のソースも gekidan/ も無いふつうのプロジェクト）に準備 H（session-handoff/s1-c1 を除く）を足し、
# 偽の道具を置かずに .tools/bin の道具で kantoku fix --json を回す。3 つの道具の source が写しの外で、
# exit=0、tools が []、rechecked が true、merge が ok かを確かめる。
set -u

ROOT="$(pwd)"
src="${ROOT}/Daihon/examples/v2"
sample="${ROOT}/Daihon/examples/sample-project"
tools_bin="${ROOT}/.tools/bin"
for c in git jq awk; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない" >&2; exit 77; }
done
for t in daihon sakka kantoku; do
  [ -x "${tools_bin}/${t}" ] || { echo ".tools/bin/${t} が見つからない" >&2; exit 77; }
done
[ -d "${src}" ] || { echo "Daihon/examples/v2 が見つからない" >&2; exit 77; }
[ -x "${sample}/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli が見つからない" >&2; exit 77; }

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
W="${D}/w"
H="${D}/h"
mkdir -p "${H}" || exit 1

cp -R "${src}" "${W}" || { echo "NG: 見本の写しに失敗した"; exit 1; }

# 準備 H: 写しの session-handoff から s1-c1 を、定義・記録・再実行用スクリプトの 3 つとも除く
( cd "${W}" \
  && awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" \
  && cp "${H}/sh.md" daihon/scenarios/session-handoff.md \
  && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" \
  && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json \
  && rm -f daihon/state/scripts/session-handoff/s1-c1.sh ) \
  || { echo "NG: 準備 H に失敗した"; exit 1; }

( cd "${W}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) \
  || { echo "NG: git の準備に失敗した"; exit 1; }

( cd "${W}" && SAMPLE_CLI_FULL=1 PATH="${tools_bin}:${sample}:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "${D}/out.json" 2> "${D}/err.txt" )
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

# 1. 3 つの道具の source がどれも $W の外
W_real="$(cd "${W}" && pwd -P)"
srcs=""
for t in daihon sakka kantoku; do
  info="$(cd "${W}" && PATH="${tools_bin}:${PATH}" "${t}" build-info --json 2>/dev/null)"
  s="$(printf '%s\n' "${info}" | jq -r '.source // empty' 2>/dev/null)"
  if [ -z "${s}" ]; then
    ng "${t} build-info --json の source が読めない"
    continue
  fi
  srcs="${srcs} ${t}"
  case "${s}" in
    "${W}"|"${W}/"*|"${W_real}"|"${W_real}/"*) ng "${t} の source が写し（W）の中にある" ;;
  esac
done

# 2. exit=0
[ "${code}" -eq 0 ] || ng "kantoku fix の終了コードが ${code}（0 のはず）"

# 3. out.json の tools・rechecked・merge
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "--json の出力が JSON として読めない"
else
  tools="$(jq -c '.tools' "${D}/out.json")"
  [ "${tools}" = "[]" ] || ng "out.json の tools が [] でない: ${tools}"
  rechecked="$(jq -c '.rechecked' "${D}/out.json")"
  [ "${rechecked}" = "true" ] || ng "out.json の rechecked が true でない: ${rechecked}"
  merge="$(jq -r '.merge' "${D}/out.json")"
  [ "${merge}" = "ok" ] || ng "out.json の merge が ok でない: ${merge}"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.json"
  sed -n '1,60p' "${D}/out.json"
  echo "--- 標準エラー（最後の 10 行）"
  tail -n 10 "${D}/err.txt"
  exit 1
fi
echo "ok: source は写しの外（${srcs# }）、exit=0、tools=[]、rechecked=true、merge=ok"
exit 0
