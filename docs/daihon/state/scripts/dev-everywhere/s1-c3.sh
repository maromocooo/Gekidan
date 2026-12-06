#!/usr/bin/env bash
# daihon-check: dev-everywhere/s1-c3
# def-hash: sha256:884f477d0acfe17db10f94c1b853d31ab9f2848a511207e78fb3063befeea2fc
# Gekidan の HEAD が指す 3 つのサブモジュールの commit が、どれもそのサブモジュールの origin/dev に入っているかを確かめる。
set -u

if ! git rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
  echo "このフォルダは git のリポジトリではない（実行できない）"
  exit 77
fi

tree="$(git ls-tree HEAD Daihon Kantoku Sakka)"
fail=0
for sub in Daihon Kantoku Sakka; do
  commit="$(printf '%s\n' "${tree}" | awk -v s="${sub}" '$2 == "commit" && $4 == s { print $3 }')"
  if [ -z "${commit}" ]; then
    echo "NG: git ls-tree HEAD に ${sub} のサブモジュールの commit が出ない"
    fail=1
    continue
  fi
  if ! git -C "${sub}" rev-parse --git-dir >/dev/null 2>&1; then
    echo "サブモジュール ${sub} が checkout されていない（実行できない）"
    exit 77
  fi
  git -C "${sub}" merge-base --is-ancestor "${commit}" origin/dev >/dev/null 2>&1
  code=$?
  if [ "${code}" -ne 0 ]; then
    echo "NG: ${sub} の ${commit} について merge-base --is-ancestor origin/dev の終了コードが ${code}（dev に入っていない）"
    fail=1
  else
    echo "OK: ${sub} ${commit} は origin/dev に入っている"
  fi
done

exit "${fail}"
