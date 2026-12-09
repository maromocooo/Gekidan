#!/usr/bin/env bash
# daihon-check: script-start-busy-retry/s1-c1
# def-hash: sha256:023838318c755df68f6f307f4d32e095880f9cba2412e398029f6bf24556f870
# kantoku-core の text_file_busy のテストが全部通り、本数が足りていることを確かめる
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため実行できない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
out="${d}/busy.txt"

(cd Kantoku && cargo test --offline --locked -p kantoku-core text_file_busy > "${out}" 2>&1)
rc=$?
echo "rc=${rc}"

if [ "${rc}" -ne 0 ]; then
  echo "NG: cargo test の終了コードが 0 でない（rc=${rc}）"
  exit 1
fi

if grep -q 'FAILED' "${out}"; then
  echo "NG: 出力に FAILED の行がある"
  exit 1
fi

if ! grep -q 'test result:' "${out}"; then
  echo "NG: 出力に test result: の行が無い"
  exit 1
fi

if grep 'test result:' "${out}" | grep -v -q '^test result: ok\.'; then
  echo "NG: test result: ok. で始まらない test result: の行がある"
  exit 1
fi

bad="$(grep 'test result:' "${out}" | awk '{
  f = -1; ig = -1
  for (i = 1; i <= NF; i++) {
    w = $i; sub(/[;,]$/, "", w)
    if (w == "failed") f = $(i-1)
    if (w == "ignored") ig = $(i-1)
  }
  if (f != 0 || ig != 0) print
}')"
if [ -n "${bad}" ]; then
  echo "NG: failed か ignored が 0 でない test result: の行がある"
  exit 1
fi

passed="$(grep 'test result:' "${out}" | awk '{
  for (i = 1; i <= NF; i++) { w = $i; sub(/[;,]$/, "", w); if (w == "passed") s += $(i-1) }
} END { print s + 0 }')"

need=2
if [ "$(uname -s)" = Linux ]; then
  need=3
fi
echo "passed=${passed} need=${need}"

if [ "${passed}" -lt "${need}" ]; then
  echo "NG: text_file_busy のテストの passed の合計が ${passed} で、${need} 以上でない"
  exit 1
fi

exit 0
