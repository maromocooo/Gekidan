#!/usr/bin/env bash
# daihon-check: approve-commit/s3-c1
# def-hash: sha256:e143cbaf4f4b0c651713978f15238d87f61afb7b2d3778ccf4fe6e428109ec34
# 目印 DAIHON_AGENT があると、設定が有効でも断り、承認の記録も git も変えない

ROOT="$(pwd)"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

# 準備 A
cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${D}/app" || { echo "NG: 写した先に入れない"; exit 1; }
printf '\n[commit]\napprovals = true\n' >> .daihon.toml
git init -q -b dev && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit に失敗した"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}" GIT_AUTHOR_NAME=approver GIT_AUTHOR_EMAIL=approver@example.invalid GIT_COMMITTER_NAME=approver GIT_COMMITTER_EMAIL=approver@example.invalid

git rev-parse HEAD > "${D}/head.txt"
cp daihon/state/approvals.json "${D}/appr.json" || { echo "NG: daihon/state/approvals.json を写せない"; exit 1; }

DAIHON_AGENT=caller-x daihon approve persona two-machine-dev > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"

fail=0
[ "${code}" -ne 0 ] || { echo "NG: 目印つきの daihon approve の終了コードが 0"; fail=1; }
grep -qF 'DAIHON_AGENT' "${D}/out.txt" || { echo "NG: out.txt に DAIHON_AGENT が無い"; fail=1; }
now="$(git rev-parse HEAD)"
[ "${now}" = "$(cat "${D}/head.txt")" ] || { echo "NG: HEAD が変わった（${now}）"; fail=1; }
cmp -s daihon/state/approvals.json "${D}/appr.json" || { echo "NG: daihon/state/approvals.json が変わった"; fail=1; }

if [ "${fail}" -ne 0 ]; then
  echo "--- out.txt ---"; cat "${D}/out.txt"
  exit 1
fi
echo "OK"
exit 0
