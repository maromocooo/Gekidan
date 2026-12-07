#!/usr/bin/env bash
# daihon-check: agent-cannot-check/s1-c2
# def-hash: sha256:40e3246c5c27cce14b253ab84f48a21c0f1fead244bae045b944edee24c8576d
# s1-c1 と同じ準備（見本の写し・git init・daihon init-integration claude）のあと、
# daihon context --for worker の出力と、kantoku fix --dry-run が起票したタスクの中身の
# どちらも、最後に「チェックを付けるのは Kantoku の見張り役だけ。作業エージェントは台本ディレクトリに書き込まない。」
# が出るか確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
if [ ! -d "${src}" ]; then
  echo "見本 Daihon/examples/v2 が見つからないため、この環境では確かめられない"
  exit 77
fi
for c in daihon kantoku git; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} コマンドが見つからないため、この環境では確かめられない"
    exit 77
  fi
done

rule="チェックを付けるのは Kantoku の見張り役だけ。作業エージェントは台本ディレクトリに書き込まない。"

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-agentcheck-s1c2.XXXXXX")"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-agentcheck"
cp -R "${src}" "${w}" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${w}" || { echo "NG: 写した先に移れない"; exit 1; }
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }
if ! daihon init-integration claude >/dev/null 2>&1; then
  echo "NG: 準備の daihon init-integration claude が失敗した"
  exit 1
fi

# 出力の最後（空行を除いた最後の行）に決まりの文が入っているか
last_line() {
  printf '%s\n' "$1" | awk 'NF { l = $0 } END { print l }'
}

fail=0

ctx="$(daihon context --scenario session-handoff --for worker 2>&1)"
ctx_code=$?
printf '%s\n' "${ctx}" | tail -n 3
ctx_last="$(last_line "${ctx}")"
case "${ctx_last}" in
  *"${rule}"*) : ;;
  *)
    echo "NG: daihon context --for worker の出力の最後に決まりの文が出ない（終了コード ${ctx_code}、最後の行: ${ctx_last}）"
    fail=1
    ;;
esac

fix_out="$(KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run 2>&1)"
fix_code=$?
printf '%s\n' "${fix_out}" | head -n 1

set -- .kantoku/tasks/*-session-handoff.md
if [ ! -f "$1" ]; then
  echo "NG: kantoku fix --dry-run のあと .kantoku/tasks/*-session-handoff.md が無い（終了コード ${fix_code}）"
  exit 1
fi
task="$(cat .kantoku/tasks/*-session-handoff.md 2>&1)"
printf '%s\n' "${task}" | tail -n 3
task_last="$(last_line "${task}")"
case "${task_last}" in
  *"${rule}"*) : ;;
  *)
    echo "NG: cat .kantoku/tasks/*-session-handoff.md の出力の最後に決まりの文が出ない（最後の行: ${task_last}）"
    fail=1
    ;;
esac

exit "${fail}"
