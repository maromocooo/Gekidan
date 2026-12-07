#!/usr/bin/env bash
# daihon-check: v1-migrate/s1-c2
# def-hash: sha256:6be9c8d813f67f86be3f24692d0000514db8f10e2b6be999cc4b49134e097480
# v1 の見本（Daihon/examples/scenarios）を写した git リポジトリで、s1-c1 の続きとして daihon migrate を実行し、
# 終了コード 0 で「作成: daihon/scenarios.md」が出て、git status --porcelain scenarios が空（v1 のファイルはそのまま）であることを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
root="$(pwd)"
examples="${root}/Daihon/examples"
[ -d "${examples}/scenarios" ] || examples="${HOME}/Gekidan/Daihon/examples"
if [ ! -d "${examples}/scenarios" ]; then
  echo "見本（Daihon/examples/scenarios）が見つからない"; exit 77
fi
for t in daihon git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} が見つからない"; exit 77; }
done

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
w="${d}/try-migrate"
mkdir "${w}" || { echo "NG: 一時フォルダを作れない"; exit 1; }
cp -R "${examples}/scenarios" "${w}/" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
git init -q && git add -A && git commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

# s1-c1 の手順（ここでは結果を確かめない）
daihon migrate --dry-run >/dev/null 2>&1

out="$(daihon migrate 2>&1)"
code=$?
echo "${out}"
echo "--- daihon migrate の終了コード: ${code}"
st="$(git status --porcelain scenarios 2>&1)"
echo "--- git status --porcelain scenarios:"
echo "${st}"

ok=0
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon migrate の終了コードが 0 でない（${code}）"; ok=1
fi
if ! printf '%s\n' "${out}" | grep -qF "作成: daihon/scenarios.md"; then
  echo "NG: 「作成: daihon/scenarios.md」の行が出ない"; ok=1
fi
if [ -n "${st}" ]; then
  echo "NG: git status --porcelain scenarios が何かを出した（v1 のファイルが変わった）"; ok=1
fi
exit "${ok}"
