#!/usr/bin/env bash
# daihon-check: write-no-leftovers/s3-c1
# def-hash: sha256:37023dd56ff50c74e00ab3c6a6be1fa432c9b16ca44d50e5428a724df5580b77
# {prompt} も {prompt_file} も無い SAKKA_AGENT_CMD で sakka write を打つと、
# 起動したコマンドの最後の引数にプロンプトの全文が足されるかを確かめる
# （引数の数が 1、最後の引数が 200 バイト以上、SAKKA_PROMPT_FILE の中身と同じ）。
set -u

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "SKIP: .tools/bin/sakka が無い"
  exit 77
fi
command -v git > /dev/null 2>&1 || { echo "SKIP: git が無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
W="${d}/try-agent-args"
mkdir -p "${W}/app"
printf '%s\n' 'echo "$#" > ../argc.txt' 'for a; do last=$a; done' 'printf %s "$last" > ../last.txt' 'cp "$SAKKA_PROMPT_FILE" ../prompt.txt' > "${W}/args.sh"

cd "${W}/app" || exit 1
git init -q || { echo "FAIL: git init"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" SAKKA_AGENT_CMD="sh ${W}/args.sh" sakka write --root . > "${W}/out.txt" 2>&1

fail=0
argc="$(cat "${W}/argc.txt" 2>/dev/null)"
if [ "${argc}" != "1" ]; then
  echo "FAIL: argc.txt の中身が 1 ではない（中身: ${argc}）"
  fail=1
fi
if [ -f "${W}/last.txt" ]; then
  size="$(wc -c < "${W}/last.txt" | tr -d ' ')"
else
  size=0
fi
if [ "${size}" -lt 200 ]; then
  echo "FAIL: last.txt が 200 バイト未満（${size} バイト）"
  fail=1
fi
if ! cmp "${W}/last.txt" "${W}/prompt.txt" > /dev/null 2>&1; then
  echo "FAIL: cmp last.txt prompt.txt の終了コードが 0 ではない（最後の引数がプロンプトの全文と違う）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- sakka write の出力"; cat "${W}/out.txt"
  exit 1
fi
echo "OK"
exit 0
