#!/usr/bin/env bash
# daihon-check: gekidan-new-project/s2-c2
# def-hash: sha256:48118576135246fc7aa6c7a84ae7280cc08bc5238c43e249082bc5b6ce57b7cc
# git の名義が無くて commit できないとき、gekidan new は作ったものを残し、commit できなかったことと打つコマンド（git config）を出す。
set -u

# gekidan new は目印 DAIHON_AGENT があると断る作り（r7）なので、目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、gekidan new が断る。目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
for c in git cargo; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo ".tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 N
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
export GEKIDAN_HOME="${D}/home" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" PATH="${ROOT}/.tools/bin:${PATH}" \
  GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

# git の名義が無い状態にする
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
export GIT_CONFIG_GLOBAL="${D}/empty-gitconfig" GIT_CONFIG_NOSYSTEM=1
: > "${D}/empty-gitconfig"

fail=0
ng() { echo "NG: $*"; fail=1; }

"${G}" new "${D}/noname" --name noname > "${D}/out.txt" 2>&1
echo "exit=$?"
git -C "${D}/noname" rev-parse --verify -q HEAD
head_code=$?
echo "head=${head_code}"

[ -f "${D}/noname/.daihon.toml" ] || ng "\$D/noname/.daihon.toml が無い（作ったものが残っていない）: $(head -c 300 "${D}/out.txt" | tr '\n' ' ')"
[ -f "${D}/noname/daihon/spec.md" ] || ng "\$D/noname/daihon/spec.md が無い（作ったものが残っていない）"
[ "${head_code}" -ne 0 ] || ng "名義が無いのに HEAD がある（head=0、commit ができてしまった）"
grep -qF 'commit' "${D}/out.txt" || ng "out.txt に commit が無い: $(head -c 300 "${D}/out.txt" | tr '\n' ' ')"
grep -qF 'git config' "${D}/out.txt" || ng "out.txt に git config が無い: $(head -c 300 "${D}/out.txt" | tr '\n' ' ')"

exit "${fail}"
