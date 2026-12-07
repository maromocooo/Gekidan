#!/usr/bin/env bash
# daihon-check: v1-migrate/s1-c1
# def-hash: sha256:1118e89cfb8ceabd317d7545ab780cd0f12995972bd98e66459d2d4051ccb512
# v1 の見本（Daihon/examples/scenarios）を写した git リポジトリで daihon migrate --dry-run を実行し、
# 終了コード 0・「作る予定」の行・V2-CHECK-ARROW の注意が出て、git status --porcelain が空であることを確かめる。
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

out="$(daihon migrate --dry-run 2>&1)"
code=$?
echo "${out}"
echo "--- daihon migrate --dry-run の終了コード: ${code}"
st="$(git status --porcelain 2>&1)"
echo "--- git status --porcelain:"
echo "${st}"

ok=0
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon migrate --dry-run の終了コードが 0 でない（${code}）"; ok=1
fi
for f in daihon/spec.md daihon/personas/owner.md; do
  if ! printf '%s\n' "${out}" | grep -qF "作る予定: ${f}"; then
    echo "NG: 「作る予定: ${f}」の行が出ない"; ok=1
  fi
done
if ! printf '%s\n' "${out}" | grep -F 'V2-CHECK-ARROW' | grep -q '区切り'; then
  echo "NG: 区切りのないチェックが V2-CHECK-ARROW になるという注意が出ない"; ok=1
fi
if [ -n "${st}" ]; then
  echo "NG: git status --porcelain が何かを出した（dry-run でファイルが変わった）"; ok=1
fi
exit "${ok}"
