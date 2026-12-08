#!/usr/bin/env bash
# daihon-check: approve-commit/s1-c2
# def-hash: sha256:55e1544cc65293ed4392d815afdf54da45987c6399b07650efe75863f68dba46
# 設定が有効なら、承認の記録がまだ git に無いとき（最初の承認）も、その記録だけがその場で commit される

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
git init -q -b dev && rm daihon/state/approvals.json && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit に失敗した"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}" GIT_AUTHOR_NAME=approver GIT_AUTHOR_EMAIL=approver@example.invalid GIT_COMMITTER_NAME=approver GIT_COMMITTER_EMAIL=approver@example.invalid

daihon approve persona solo-dev > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"
[ "${code}" -eq 0 ] || ng "daihon approve の終了コードが ${code}"

ls_out="$(git ls-files daihon/state/approvals.json 2>/dev/null)"
[ "${ls_out}" = "daihon/state/approvals.json" ] || ng "git ls-files の出力が daihon/state/approvals.json でない（${ls_out}）"

files="$(git show --name-only --format= HEAD 2>/dev/null | sed '/^$/d')"
[ "${files}" = "daihon/state/approvals.json" ] || ng "HEAD の commit のファイルが daihon/state/approvals.json だけでない（$(echo "${files}" | tr '\n' ' ')）"

st="$(git status --porcelain 2>/dev/null)"
[ -z "${st}" ] || ng "git status --porcelain の出力が空でない（$(echo "${st}" | tr '\n' ' ')）"

br="$(git branch --show-current 2>/dev/null)"
[ "${br}" = "dev" ] || ng "ブランチが dev でない（${br}）"

if [ "${fail}" -ne 0 ]; then
  echo "--- out.txt ---"; cat "${D}/out.txt"
  echo "--- git status ---"; printf '%s\n' "${st}"
  exit 1
fi
echo "OK"
exit 0
