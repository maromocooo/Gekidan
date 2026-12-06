#!/usr/bin/env bash
# daihon-check: gekidan-new-project/s1-c2
# def-hash: sha256:b1062794cfb580091ab03cee6f51eb51c3748aa4d2e4e482f383bb6fd8a21afa
# gekidan new --agent codex で作ると、Sakka のスキルが codex 向けの場所に入り、.claude はできず、次の頼み方が出る。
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

fail=0
ng() { echo "NG: $*"; fail=1; }

"${G}" new "${D}/codex-app" --name codex-app --agent codex > "${D}/out.txt" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"
if [ "${code}" -ne 0 ]; then
  ng "gekidan new の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${D}/err.txt" | tr '\n' ' ')"
fi

[ -f "${D}/codex-app/.agents/skills/sakka/SKILL.md" ] || ng "\$D/codex-app/.agents/skills/sakka/SKILL.md が無い"
[ ! -e "${D}/codex-app/.claude" ] || ng "\$D/codex-app/.claude がある"
grep -qF 'gekidan ask codex-app' "${D}/out.txt" \
  || ng "out.txt に gekidan ask codex-app が無い: $(head -c 300 "${D}/out.txt" | tr '\n' ' ')"

exit "${fail}"
