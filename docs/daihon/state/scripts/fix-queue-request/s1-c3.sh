#!/usr/bin/env bash
# daihon-check: fix-queue-request/s1-c3
# def-hash: sha256:bfc3cd7874ab26f54575fbdf3e31e61c6874404872c3a374892e87b09ca0af52
# 目印のある所からは --enqueue も --dequeue も受け付けず、順番待ちは変わらないことを確かめる。
set -u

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

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${d}/w" || { echo "NG: 見本 Daihon/examples/v2 を写せない"; exit 1; }
cd "${d}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写した見本で git commit できない"; exit 1; }

export PATH="${ROOT}/.tools/bin:${PATH}"
f="daihon/state/fix-queue.json"
fail=0

out1="$(DAIHON_AGENT=caller-x kantoku fix --enqueue session-start 2>&1; echo "exit=$?")"
exists1=0
[ -e "${f}" ] && exists1=1

out_plain="$(kantoku fix --enqueue session-start 2>&1; echo "exit=$?")"
out2="$(DAIHON_AGENT=caller-x kantoku fix --dequeue session-start 2>&1; echo "exit=$?")"
qj="$(kantoku fix --queue --json 2>/dev/null)"

echo "--- 目印つき --enqueue ---"; printf '%s\n' "${out1}"
echo "--- 目印なし --enqueue ---"; printf '%s\n' "${out_plain}"
echo "--- 目印つき --dequeue ---"; printf '%s\n' "${out2}"
echo "--- --queue --json ---"; printf '%s\n' "${qj}"

code1="$(printf '%s\n' "${out1}" | sed -n 's/^exit=//p' | tail -n 1)"
code2="$(printf '%s\n' "${out2}" | sed -n 's/^exit=//p' | tail -n 1)"

if [ -z "${code1}" ] || [ "${code1}" = "0" ]; then
  echo "NG: 目印つきの --enqueue session-start の終了コードが 0 でないことにならない（${code1:-読めない}）"; fail=1
fi
if [ -z "${code2}" ] || [ "${code2}" = "0" ]; then
  echo "NG: 目印つきの --dequeue session-start の終了コードが 0 でないことにならない（${code2:-読めない}）"; fail=1
fi
printf '%s\n' "${out1}" | grep -q 'DAIHON_AGENT' || { echo "NG: 目印つきの --enqueue の出力に DAIHON_AGENT が無い"; fail=1; }
printf '%s\n' "${out2}" | grep -q 'DAIHON_AGENT' || { echo "NG: 目印つきの --dequeue の出力に DAIHON_AGENT が無い"; fail=1; }
[ "${exists1}" = "0" ] || { echo "NG: 目印つきの --enqueue のあとに ${f} ができている"; fail=1; }

n="$(printf '%s\n' "${qj}" | jq '[.. | objects | select(.scenario? == "session-start")] | length' 2>/dev/null)"
case "${n:-}" in
  ''|0|*[!0-9]*)
    echo "NG: 最後の --queue --json の出力に scenario が session-start の項目が無い（${n:-読めない}）"; fail=1 ;;
esac

exit "${fail}"
