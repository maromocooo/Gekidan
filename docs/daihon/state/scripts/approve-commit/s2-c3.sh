#!/usr/bin/env bash
# daihon-check: approve-commit/s2-c3
# def-hash: sha256:d0e47e3dc087a43b42c02e6e974411582a770c075fc56e54f57f0c8afb8c8743
# git の名義が無くて commit できないときも、承認だけ記録して終了コード 0、index を積んだまま残さない

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が付いているので、この環境では確かめられない"
  exit 77
fi

ROOT="$(pwd)"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${D}/app" || { echo "NG: 写した先に入れない"; exit 1; }
printf '\n[commit]\napprovals = true\n' >> .daihon.toml
git init -q -b dev && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit に失敗した"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}"

# git の名義が無い状態にする
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL EMAIL
git config user.useConfigOnly true
: > "${D}/empty-gitconfig"
export GIT_CONFIG_GLOBAL="${D}/empty-gitconfig" GIT_CONFIG_NOSYSTEM=1

git status --porcelain > "${D}/before.txt"

daihon approve persona two-machine-dev > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"
[ "${code}" -eq 0 ] || ng "daihon approve の終了コードが ${code}"

cnt="$(git rev-list --count HEAD 2>/dev/null)"
[ "${cnt}" = "1" ] || ng "commit の数が 1 でない（${cnt}）"

cached="$(git diff --cached --name-only 2>&1)"
[ -z "${cached}" ] || ng "git diff --cached --name-only の出力が空でない（${cached}）"

daihon status > "${D}/status.txt" 2>&1
grep -F 'two-machine-dev' "${D}/status.txt" | grep -qF '承認済み' \
  || ng "daihon status で two-machine-dev が承認済みでない"

grep -qF 'git config' "${D}/out.txt" || ng "out.txt に git config が無い"
grep -qF 'git commit' "${D}/out.txt" || ng "out.txt に git commit が無い"
grep -qF 'daihon/state/approvals.json' "${D}/out.txt" || ng "out.txt に daihon/state/approvals.json が無い"

if [ "${fail}" -ne 0 ]; then
  echo "--- out.txt ---"; cat "${D}/out.txt"
  exit 1
fi
echo "OK"
exit 0
