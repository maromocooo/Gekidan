#!/usr/bin/env bash
# daihon-check: write-no-leftovers/s2-c2
# def-hash: sha256:f6e6a8e9bfd594221ae23430f128060638e10b0d6a5a71b3b367c3ccf9ac2267
# commit 済みで変更の無い .gitignore を持つリポジトリで sakka write（偽の Sakka）を打ったあと、
# .gitignore が台本と同じ commit に入り、足された .daihon/ の行ごと commit され、
# .gitignore に変更が残っていないかを確かめる。
set -u

ROOT="$(pwd)"
for t in sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "SKIP: .tools/bin/${t} が無い"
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
W="${d}/try-leftover-clean"
mkdir -p "${W}/app"
printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "${W}/gitconfig"
printf 'daihon init --v2 --project app > /dev/null && cp -R "%s/Daihon/examples/v2/daihon/." daihon/ && rm -rf daihon/state\n' "${ROOT}" > "${W}/agent.sh"

cd "${W}/app" || exit 1
export GIT_CONFIG_GLOBAL="${W}/gitconfig"
git init -q || { echo "FAIL: git init"; exit 1; }
printf 'target/\n' > .gitignore
git add .gitignore && git commit -qm base || { echo "FAIL: 準備の commit"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" SAKKA_AGENT_CMD="sh ${W}/agent.sh" sakka write --root . > "${W}/out.txt" 2>&1
code=$?

shown="$(git show --name-only --format= HEAD 2>&1)"
ignore="$(git show HEAD:.gitignore 2>&1)"
st="$(git status --short .gitignore 2>&1)"

fail=0
if [ "${code}" -ne 0 ]; then
  echo "FAIL: sakka write の終了コードが ${code}"
  fail=1
fi
for f in .gitignore daihon/spec.md; do
  if ! printf '%s\n' "${shown}" | grep -qxF -- "${f}"; then
    echo "FAIL: git show --name-only の出力に ${f} が無い"
    fail=1
  fi
done
for l in 'target/' '.daihon/'; do
  if ! printf '%s\n' "${ignore}" | grep -qxF -- "${l}"; then
    echo "FAIL: git show HEAD:.gitignore の出力に ${l} の行が無い"
    fail=1
  fi
done
if [ -n "${st}" ]; then
  echo "FAIL: git status --short .gitignore が何か出した"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- git show --name-only"; printf '%s\n' "${shown}"
  echo "--- git show HEAD:.gitignore"; printf '%s\n' "${ignore}"
  echo "--- git status --short .gitignore"; printf '%s\n' "${st}"
  echo "--- sakka write の出力"; cat "${W}/out.txt"
  exit 1
fi
echo "OK"
exit 0
