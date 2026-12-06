#!/usr/bin/env bash
# daihon-check: fix-stop-owner-return/s3-c2
# def-hash: sha256:f27ed79e84d5c57c4f857f6d40db1ec06e3a106349d8e7dfe7cd3465375cefaa
# 見本 v2 を一時フォルダに写して --dry-run でタスクを起票し、
# タスクに、原因が「台本」の行に食い違うチェックの id を書く書き方があるかを確かめる。

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからないので実行できない"
  exit 77
fi
if [ ! -d Daihon/examples/v2 ]; then
  echo "Daihon/examples/v2 が無いので実行できない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-fsor6"
cp -R Daihon/examples/v2 "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: git の準備ができない"; exit 1; }

out="$(KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run 2>&1)"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "${out}"
  echo "NG: kantoku fix --dry-run が終了コード ${code} で終わった"
  exit 1
fi

task="$(cat .kantoku/tasks/*-session-handoff.md 2>/dev/null)"
if [ -z "${task}" ]; then
  echo "NG: .kantoku/tasks/*-session-handoff.md のタスクができていない"
  exit 1
fi

# 原因が「台本」の行（KANTOKU_CAUSE: 台本）に、食い違うチェックの id（s1-c2 のような形）を書く書き方
if ! printf '%s\n' "${task}" | grep -E 'KANTOKU_CAUSE: *台本' | grep -F '食い違うチェック' | grep -Eq 's[0-9]+-c[0-9]+'; then
  echo "NG: タスクに、原因が「台本」の行に食い違うチェックの id を書く書き方が無い"
  exit 1
fi

exit 0
