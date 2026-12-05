#!/usr/bin/env bash
# daihon-check: write-no-leftovers/s1-c1
# def-hash: sha256:ffb8314309d6bc4b0c2cbad0735f55c2af24b9899d775a1cfa96ec275067df6e
# 空のリポジトリで sakka install と sakka write（偽の Sakka）を打ったあと、
# commit に .gitignore・.daihon.toml・台本が入り、残るのはスキルのフォルダだけかを確かめる。
set -u

ROOT="$(pwd)"
for t in sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "SKIP: ${ROOT}/.tools/bin/${t} が無い"
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2/daihon" ]; then
  echo "SKIP: Daihon/examples/v2/daihon が無い"
  exit 77
fi
command -v git > /dev/null 2>&1 || { echo "SKIP: git が無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
W="${d}/try-leftover"
mkdir -p "${W}/app"
printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "${W}/gitconfig"
printf 'daihon init --v2 --project app > /dev/null && cp -R "%s/Daihon/examples/v2/daihon/." daihon/ && rm -rf daihon/state\n' "${ROOT}" > "${W}/agent.sh"

cd "${W}/app" || exit 1
GIT_CONFIG_GLOBAL="${W}/gitconfig" git init -q || { echo "FAIL: git init"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" sakka install --target claude --root .
PATH="${ROOT}/.tools/bin:${PATH}" GIT_CONFIG_GLOBAL="${W}/gitconfig" SAKKA_AGENT_CMD="sh ${W}/agent.sh" sakka write --root . > "${W}/out1.txt" 2>&1
code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  echo "FAIL: sakka write の終了コードが ${code}"
  fail=1
fi

tree="$(GIT_CONFIG_GLOBAL="${W}/gitconfig" git ls-tree -r --name-only HEAD 2>&1)"
for f in .gitignore .daihon.toml daihon/spec.md; do
  if ! printf '%s\n' "${tree}" | grep -qxF -- "${f}"; then
    echo "FAIL: HEAD に ${f} が無い"
    fail=1
  fi
done
if printf '%s\n' "${tree}" | grep -q '^\.claude/'; then
  echo "FAIL: HEAD に .claude/ で始まるものがある"
  fail=1
fi
if printf '%s\n' "${tree}" | grep -q '^daihon/state/'; then
  echo "FAIL: HEAD に daihon/state/ で始まるものがある"
  fail=1
fi

status="$(GIT_CONFIG_GLOBAL="${W}/gitconfig" git status --short --untracked-files=all 2>&1)"
bad="$(printf '%s\n' "${status}" | grep -v '^$' | grep -v '^.. \.claude/' || true)"
if [ -n "${bad}" ]; then
  echo "FAIL: git status に .claude/ 以外の行がある:"
  printf '%s\n' "${bad}"
  fail=1
fi

if ! grep -F '.claude/skills/sakka' "${W}/out1.txt" | grep -F 'commit' | grep -qF '.gitignore'; then
  echo "FAIL: out1.txt に .claude/skills/sakka と commit と .gitignore を 1 行に含む行が無い"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- ls-tree"; printf '%s\n' "${tree}"
  echo "--- status"; printf '%s\n' "${status}"
  echo "--- out1.txt"; cat "${W}/out1.txt"
  exit 1
fi
echo "OK"
exit 0
