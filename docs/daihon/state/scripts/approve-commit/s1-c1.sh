#!/usr/bin/env bash
# daihon-check: approve-commit/s1-c1
# def-hash: sha256:5777f30214c555e5da26a92b9d73ce73a5bbcf2ce4d68fbe5d7963713caba41f
# 設定が有効なら、承認の記録だけがその場で commit される（index とほかの変更は残る）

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
git init -q -b dev && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit に失敗した"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}" GIT_AUTHOR_NAME=approver GIT_AUTHOR_EMAIL=approver@example.invalid GIT_COMMITTER_NAME=approver GIT_COMMITTER_EMAIL=approver@example.invalid

echo x > notes.txt && git add notes.txt && printf 'memo\n' >> daihon/triage.md \
  || { echo "NG: index と変更の準備に失敗した"; exit 1; }

daihon approve persona two-machine-dev > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"
[ "${code}" -eq 0 ] || ng "daihon approve の終了コードが ${code}"

count="$(git rev-list --count HEAD 2>/dev/null)"
[ "${count}" = "2" ] || ng "commit の数が 2 でない（${count}）"

last="$(git log -1 --format='%an|%s' 2>/dev/null)"
an="${last%%|*}"
subj="${last#*|}"
[ "${an}" = "approver" ] || ng "HEAD の名義が approver でない（${an}）"
case "${subj}" in
  *"daihon approve persona two-machine-dev"*) ;;
  *) ng "HEAD の題名に daihon approve persona two-machine-dev が無い（${subj}）" ;;
esac

files="$(git show --name-only --format= HEAD 2>/dev/null | sed '/^$/d')"
[ "${files}" = "daihon/state/approvals.json" ] || ng "HEAD の commit のファイルが daihon/state/approvals.json だけでない（$(echo "${files}" | tr '\n' ' ')）"

st="$(git status --porcelain 2>/dev/null)"
printf '%s\n' "${st}" | grep -qx 'A  notes.txt' || ng "git status に 'A  notes.txt' の行が無い"
printf '%s\n' "${st}" | grep -qx ' M daihon/triage.md' || ng "git status に ' M daihon/triage.md' の行が無い"
if printf '%s\n' "${st}" | grep -q 'daihon/state/approvals.json'; then
  ng "git status に daihon/state/approvals.json の行がある"
fi

short="$(git rev-parse --short=7 HEAD 2>/dev/null)"
[ -n "${short}" ] && grep -qF "${short}" "${D}/out.txt" || ng "out.txt に HEAD の commit の先頭 7 文字（${short}）が無い"
grep -qF 'daihon/state/approvals.json' "${D}/out.txt" || ng "out.txt に daihon/state/approvals.json が無い"

status_out="$(daihon status 2>&1)"
printf '%s\n' "${status_out}" | grep 'two-machine-dev' | grep -q '承認済み' \
  || ng "daihon status で two-machine-dev が承認済みと出ない"

if [ "${fail}" -ne 0 ]; then
  echo "--- out.txt ---"; cat "${D}/out.txt"
  echo "--- git status ---"; printf '%s\n' "${st}"
  echo "--- daihon status ---"; printf '%s\n' "${status_out}"
  exit 1
fi
echo "OK"
exit 0
