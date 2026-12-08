#!/usr/bin/env bash
# daihon-check: approve-commit/s2-c2
# def-hash: sha256:44e555f2431972a8f5221b640de7bd79c18a0a32d439980a862f8f38d42809f3
# git のリポジトリでない・承認の記録が .gitignore に当たる・HEAD がブランチを指していないときは、承認だけ記録してコマンドを出す

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が付いているので、この環境では確かめられない"
  exit 77
fi

ROOT="$(pwd)"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

export PATH="${ROOT}/.tools/bin:${PATH}" GIT_AUTHOR_NAME=approver GIT_AUTHOR_EMAIL=approver@example.invalid GIT_COMMITTER_NAME=approver GIT_COMMITTER_EMAIL=approver@example.invalid

# 準備 A（git の操作を除く部分）。引数: 置き場所
prep_files() {
  cp -R "${ROOT}/Daihon/examples/v2" "$1" || { echo "NG: 見本を写せない"; exit 1; }
  printf '\n[commit]\napprovals = true\n' >> "$1/.daihon.toml"
}
# 準備 A の git の部分（カレントディレクトリで）
prep_git() {
  git init -q -b dev && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
    || { echo "NG: 準備の commit に失敗した"; exit 1; }
}

# approve を打って exit=0・out に approvals.json と commit・status で承認済みを確かめる。引数: 名前
run_and_check() {
  local name="$1" out="${D}/out-$1.txt" code status_out
  daihon approve persona two-machine-dev > "${out}" 2>&1
  code=$?
  echo "(${name}) exit=${code}"
  [ "${code}" -eq 0 ] || ng "(${name}) daihon approve の終了コードが ${code}"
  grep -qF 'daihon/state/approvals.json' "${out}" || ng "(${name}) out.txt に daihon/state/approvals.json が無い"
  grep -qF 'commit' "${out}" || ng "(${name}) out.txt に commit が無い"
  status_out="$(daihon status 2>&1)"
  printf '%s\n' "${status_out}" | grep 'two-machine-dev' | grep -q '承認済み' \
    || ng "(${name}) daihon status で two-machine-dev が承認済みと出ない"
  if [ "${fail}" -ne 0 ]; then
    echo "--- (${name}) out.txt ---"; cat "${out}"
  fi
}

# (a) git のリポジトリでない
prep_files "${D}/a"
cd "${D}/a" || { echo "NG: (a) に入れない"; exit 1; }
if git rev-parse --git-dir >/dev/null 2>&1; then
  echo "一時フォルダの上に git のリポジトリがあるので、(a) をこの環境では確かめられない"
  exit 77
fi
run_and_check a

# (b) 承認の記録が .gitignore に当たる
prep_files "${D}/b"
cd "${D}/b" || { echo "NG: (b) に入れない"; exit 1; }
prep_git
{ printf 'daihon/state/approvals.json\n' > .gitignore && git add .gitignore \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm ignore \
  && git rm -q --cached daihon/state/approvals.json \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm untrack; } \
  || { echo "NG: (b) の準備に失敗した"; exit 1; }
head_b0="$(git rev-parse HEAD)"
st_b0="$(git status --porcelain)"
run_and_check b
head_b1="$(git rev-parse HEAD)"
st_b1="$(git status --porcelain)"
[ "${head_b0}" = "${head_b1}" ] || ng "(b) HEAD が変わった（${head_b0} → ${head_b1}）"
[ "${st_b0}" = "${st_b1}" ] || ng "(b) git status --porcelain が前後で違う（前: $(echo "${st_b0}" | tr '\n' ' ') / 後: $(echo "${st_b1}" | tr '\n' ' ')）"

# (c) HEAD がブランチを指していない
prep_files "${D}/c"
cd "${D}/c" || { echo "NG: (c) に入れない"; exit 1; }
prep_git
git checkout -q --detach || { echo "NG: (c) の準備に失敗した"; exit 1; }
head_c0="$(git rev-parse HEAD)"
run_and_check c
head_c1="$(git rev-parse HEAD)"
[ "${head_c0}" = "${head_c1}" ] || ng "(c) HEAD が変わった（${head_c0} → ${head_c1}）"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
