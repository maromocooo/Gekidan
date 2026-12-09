#!/usr/bin/env bash
# daihon-check: gekidan-new-project/s2-c2
# def-hash: sha256:bf861ae2e2fc60b456d4ef2417491403480c9c70ddfcbf7e968e27f7af724b7d
# git の名義が無くて commit できないとき、gekidan new は作ったものを残し、commit できなかったことと打つコマンド（git config）を出す。
set -u

# 中から呼ばれた印があると gekidan new は断るので、印があれば外さずに終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、印の無いシェルが要るこのチェックは確かめられない"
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

# 準備 N（gekidan のビルドの置き場は、リポジトリのルートの .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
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
