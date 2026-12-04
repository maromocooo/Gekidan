#!/usr/bin/env bash
# daihon-check: rerun-before-done/s5-c3
# def-hash: sha256:6455b619b5ded63bea7826dbd2f631af4638c692a4078ea5608fa7a8cac71b73
# Kantoku/README.md に `.kantoku-guard.json` がコードとして書いてあり、そのファイルに
# 原本の場所として Daihon/examples が書かれていて、git で追跡されていることを確かめる。
set -u

readme="Kantoku/README.md"
guard_file=".kantoku-guard.json"
[ -f "${readme}" ] || { echo "Kantoku の README がない（サブモジュールが checkout されていない）" >&2; exit 77; }

# 英語の README なので、日本語の言い回しではなくファイル名（コードとして書かれたもの）で探す
grep -qF '`.kantoku-guard.json`' "${readme}" \
  || { echo "${readme} に \`.kantoku-guard.json\` がコードとして書かれていない" >&2; exit 1; }
echo "${readme} に \`${guard_file}\` がコードとして書かれている"

[ -f "${guard_file}" ] || { echo "${guard_file} がない" >&2; exit 1; }

if command -v jq >/dev/null 2>&1; then
  jq -e '[.. | strings | sub("/$"; "")] | index("Daihon/examples") != null' "${guard_file}" >/dev/null 2>&1 \
    || { echo "${guard_file} に原本の場所として Daihon/examples が書かれていない" >&2; exit 1; }
else
  grep -q '"Daihon/examples/\{0,1\}"' "${guard_file}" \
    || { echo "${guard_file} に原本の場所として Daihon/examples が書かれていない" >&2; exit 1; }
fi
echo "${guard_file} に Daihon/examples が書かれている"

git ls-files --error-unmatch "${guard_file}" >/dev/null 2>&1
rc=$?
[ "${rc}" -eq 0 ] || { echo "git ls-files --error-unmatch ${guard_file} の終了コードが ${rc}（git で追跡されていない）" >&2; exit 1; }
echo "git ls-files --error-unmatch ${guard_file} の終了コードは 0"
exit 0
