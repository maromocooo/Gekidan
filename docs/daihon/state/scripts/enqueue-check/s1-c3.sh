#!/usr/bin/env bash
# daihon-check: enqueue-check/s1-c3
# def-hash: sha256:8276d0e56eb0107573d3327f855d91b30ca248d76a675b76792e85b2e6ac409c
# 中から呼ばれた印があると refused、目印 DAIHON_AGENT だけなら would_add、--enqueue なしの --check は使い方の誤り。
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "中から呼ばれた印 GEKIDAN_INSIDE_RUN がある環境では、このチェックは確かめられない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/kantoku" ]; then
  echo "kantoku の実行ファイルが .tools/bin に無い"
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無い"
  exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本 Daihon/examples/v2 を写せない"; exit 1; }
cd "${D}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写した見本で git commit できない"; exit 1; }

export PATH="${ROOT}/.tools/bin:${PATH}"
fail=0

GEKIDAN_INSIDE_RUN=kantoku-fix kantoku fix --enqueue session-start --check --json > "${D}/c3.json"; e1=$?
echo "exit=${e1}"
DAIHON_AGENT=caller-x kantoku fix --enqueue session-start --check --json > "${D}/c4.json"; e2=$?
echo "exit=${e2}"
kantoku fix --check; e3=$?
echo "exit=${e3}"

for f in c3.json c4.json; do
  echo "--- ${f} ---"; cat "${D}/${f}"; echo
done

[ "${e1}" != "0" ] || { echo "NG: GEKIDAN_INSIDE_RUN 付きの --check が exit=0 で終わった"; fail=1; }
o3="$(jq -r '.outcome // ""' "${D}/c3.json" 2>/dev/null)"
[ "${o3}" = "refused" ] || { echo "NG: c3.json の .outcome が refused でない（${o3:-読めない}）"; fail=1; }
jq -e '(.reasons // []) | tostring | contains("GEKIDAN_INSIDE_RUN")' "${D}/c3.json" >/dev/null 2>&1 \
  || { echo "NG: c3.json の .reasons に GEKIDAN_INSIDE_RUN が無い"; fail=1; }

[ "${e2}" = "0" ] || { echo "NG: DAIHON_AGENT=caller-x の --check が exit=0 でない（exit=${e2}）"; fail=1; }
o4="$(jq -r '.outcome // ""' "${D}/c4.json" 2>/dev/null)"
[ "${o4}" = "would_add" ] || { echo "NG: c4.json の .outcome が would_add でない（${o4:-読めない}）"; fail=1; }

[ "${e3}" != "0" ] || { echo "NG: --enqueue なしの kantoku fix --check が exit=0 で終わった"; fail=1; }

if [ -e daihon/state/fix-queue.json ]; then
  echo "NG: daihon/state/fix-queue.json ができている"
  fail=1
fi

exit "${fail}"
