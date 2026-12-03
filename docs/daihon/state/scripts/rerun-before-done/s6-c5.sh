#!/usr/bin/env bash
# daihon-check: rerun-before-done/s6-c5
# def-hash: sha256:c0be2b63e3f5d165107577674f5a1a7ad4d6de8bcd9f035f07677c65b067588f
# 開発役の目印（Kantoku の README: DAIHON_AGENT=kantoku-developer）を付けた環境で
# daihon check done-notify s2-c2 --pass と daihon approve persona two-machine-dev を打つと、
# どちらも終了コードが 0 でなく、断る文に「人の確認は人が行う決まり。回避せず、詰まりとして報告する」が入っていることを確かめる。
set -u

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for t in daihon git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} がない" >&2; exit 77; }
done
src="${root}/Daihon/examples/v2"
[ -d "${src}" ] || { echo "見本の台本がない" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

work="${d}/try-rerun-mark2"
cp -R "${src}" "${work}" || exit 1
cd "${work}" || exit 1
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 1

phrase='人の確認は人が行う決まり。回避せず、詰まりとして報告する'
fail=0
ng() { echo "NG: $*" >&2; fail=1; }

DAIHON_AGENT=kantoku-developer daihon check done-notify s2-c2 --pass > "${d}/check.log" 2>&1
check_code=$?
DAIHON_AGENT=kantoku-developer daihon approve persona two-machine-dev > "${d}/approve.log" 2>&1
approve_code=$?

[ "${check_code}" -ne 0 ] || ng "daihon check の終了コードが 0"
grep -qF "${phrase}" "${d}/check.log" || ng "daihon check の断る文に「${phrase}」がない: $(tail -n 1 "${d}/check.log")"
[ "${approve_code}" -ne 0 ] || ng "daihon approve の終了コードが 0"
grep -qF "${phrase}" "${d}/approve.log" || ng "daihon approve の断る文に「${phrase}」がない: $(tail -n 1 "${d}/approve.log")"

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
