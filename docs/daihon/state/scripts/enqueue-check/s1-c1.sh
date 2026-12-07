#!/usr/bin/env bash
# daihon-check: enqueue-check/s1-c1
# def-hash: sha256:e9d68789d9488cdf33b7beaf5be0f8f577062245e0c07ae90d6bebd389f4c576
# 入れずに確かめる: --enqueue session-start --check（文字と --json）、順番待ちのファイルができないこと、入れたあとの already。
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "中から呼ばれた印 GEKIDAN_INSIDE_RUN がある環境では、このチェックは確かめられない"
  exit 77
fi
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT がある環境では、目印の無いシェルが要るこのチェックは実行できない"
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

kantoku fix --enqueue session-start --check > "${D}/t1.txt"; e1=$?
echo "exit=${e1}"
kantoku fix --enqueue session-start --check --json > "${D}/c1.json"; e2=$?
echo "exit=${e2}"
test -e daihon/state/fix-queue.json; q=$?
echo "q=${q}"

kantoku fix --enqueue session-start; e3=$?
echo "enqueue=${e3}"
kantoku fix --enqueue session-start --check --json > "${D}/c2.json"; e4=$?
echo "exit=${e4}"
kantoku fix --queue --json > "${D}/q.json"

for f in t1.txt c1.json c2.json q.json; do
  echo "--- ${f} ---"; cat "${D}/${f}"; echo
done

[ "${e1}" = "0" ] || { echo "NG: 1 回目の --enqueue session-start --check が exit=0 でない（exit=${e1}）"; fail=1; }
[ "${e2}" = "0" ] || { echo "NG: 2 回目の --enqueue session-start --check --json が exit=0 でない（exit=${e2}）"; fail=1; }
grep -q 'session-start' "${D}/t1.txt" || { echo "NG: t1.txt に session-start が無い"; fail=1; }

o1="$(jq -r '.outcome // ""' "${D}/c1.json" 2>/dev/null)"
s1="$(jq -r '.scenario // ""' "${D}/c1.json" 2>/dev/null)"
[ "${o1}" = "would_add" ] || { echo "NG: c1.json の .outcome が would_add でない（${o1:-読めない}）"; fail=1; }
[ "${s1}" = "session-start" ] || { echo "NG: c1.json の .scenario が session-start でない（${s1:-読めない}）"; fail=1; }

[ "${q}" = "1" ] || { echo "NG: 確かめただけで daihon/state/fix-queue.json ができている（q=${q}）"; fail=1; }

[ "${e4}" = "0" ] || { echo "NG: 入れたあとの --enqueue session-start --check --json が exit=0 でない（exit=${e4}）"; fail=1; }
o2="$(jq -r '.outcome // ""' "${D}/c2.json" 2>/dev/null)"
[ "${o2}" = "already" ] || { echo "NG: c2.json の .outcome が already でない（${o2:-読めない}）"; fail=1; }

n="$(jq '[.. | objects | select(.scenario? == "session-start")] | length' "${D}/q.json" 2>/dev/null)"
[ "${n:-x}" = "1" ] || { echo "NG: q.json の scenario が session-start の項目が 1 つでない（${n:-読めない}）"; fail=1; }

exit "${fail}"
