#!/usr/bin/env bash
# daihon-check: rerun-before-done/s1-c4
# def-hash: sha256:ef3e83ca91ffc5ef6a26f7f97ff45fbbf19be9ce350a454af0597c1de7fab128
# 見本 v2 を一時フォルダに写して kantoku fix --dry-run で起票し（s1-c1 の準備と同じ）、
# タスクに「人の確認は人が行う決まり。回避せず、詰まりとして報告する」が
# 書かれているかを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }

mkdir -p "${ROOT}/.tmp"
WORK="$(mktemp -d "${ROOT}/.tmp/verify-rerun-s1c4.XXXXXX")" || exit 77
trap 'rm -rf "${WORK}"' EXIT

TRY="${WORK}/try-rerun"
cp -R "${ROOT}/Daihon/examples/v2" "${TRY}" || exit 77
cd "${TRY}" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77

if ! KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run >"${WORK}/fix.log" 2>&1; then
  echo "kantoku fix --dry-run が失敗した" >&2
  tail -n 5 "${WORK}/fix.log" >&2
  exit 1
fi

set -- .kantoku/tasks/*-session-handoff.md
[ -f "$1" ] || { echo "タスクのファイルがない" >&2; exit 1; }
cat "$@" >"${WORK}/task.md"

PHRASE='人の確認は人が行う決まり。回避せず、詰まりとして報告する'
if ! grep -qF "${PHRASE}" "${WORK}/task.md"; then
  echo "タスクに「${PHRASE}」が書かれていない" >&2
  exit 1
fi
exit 0
