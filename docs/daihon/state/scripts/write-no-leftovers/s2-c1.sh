#!/usr/bin/env bash
# daihon-check: write-no-leftovers/s2-c1
# def-hash: sha256:0196fb0ca1a78d40a730eb2b7507d2e48677db8628db173141d2bc6e4d0b7cb8
# commit 済みの .gitignore に利用者がまだ commit していない変更を持つリポジトリで
# sakka write（偽の Sakka）を打ったあと、台本は commit され、.gitignore は commit されずに
# 利用者の変更が残っているかを確かめる。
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
W="${d}/try-leftover-dirty"
mkdir -p "${W}/app"
printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "${W}/gitconfig"
printf 'daihon init --v2 --project app > /dev/null && cp -R "%s/Daihon/examples/v2/daihon/." daihon/ && rm -rf daihon/state\n' "${ROOT}" > "${W}/agent.sh"

cd "${W}/app" || exit 1
export GIT_CONFIG_GLOBAL="${W}/gitconfig"
git init -q || { echo "FAIL: git init"; exit 1; }
printf 'target/\n' > .gitignore
git add .gitignore && git commit -qm base || { echo "FAIL: 準備の commit"; exit 1; }
printf '*.log\n' >> .gitignore

PATH="${ROOT}/.tools/bin:${PATH}" SAKKA_AGENT_CMD="sh ${W}/agent.sh" sakka write --root . > "${W}/out.txt" 2>&1
code=$?

shown="$(git show --name-only --format= HEAD 2>&1)"
diffout="$(git diff .gitignore 2>&1)"

fail=0
if [ "${code}" -ne 0 ]; then
  echo "FAIL: sakka write の終了コードが ${code}"
  fail=1
fi
if ! printf '%s\n' "${shown}" | grep -qxF -- 'daihon/spec.md'; then
  echo "FAIL: git show の出力に daihon/spec.md が無い"
  fail=1
fi
if printf '%s\n' "${shown}" | grep -qxF -- '.gitignore'; then
  echo "FAIL: git show の出力に .gitignore がある"
  fail=1
fi
if ! printf '%s\n' "${diffout}" | grep -qxF -- '+*.log'; then
  echo "FAIL: git diff .gitignore の出力に +*.log の行が無い"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- git show --name-only"; printf '%s\n' "${shown}"
  echo "--- git diff .gitignore"; printf '%s\n' "${diffout}"
  echo "--- sakka write の出力"; cat "${W}/out.txt"
  exit 1
fi
echo "OK"
exit 0
