#!/usr/bin/env bash
# daihon-check: copy-link-build-only/s1-c1
# def-hash: sha256:94cf6d7b7c16b868cdc6f42298d022bd660134572f86ad11162f21a2a4355495
# 小さな v2 の台本と、git で無視するフォルダ（target・node_modules・.tools・.tmp・out）を持つ
# リポジトリを一時フォルダに作り、偽の強いモデル（写しの中で各フォルダが開けるかを書き、
# target/release/hello を実行し、.tmp/from-copy と out/from-copy を書く）で 1 回見張って、
# 写しに持ち込まれたのがビルドの置き場だけで、写しの中で書いたものが作業中のフォルダに漏れないことを確かめる。
# 決まった場所を作りっぱなしにしないよう、ROOT の代わりに毎回新しい一時フォルダを使う。
set -u
root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
for t in kantoku git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "道具が無い: ${t}"; exit 77; }
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

T="${d}/try-links-tools"
W="${d}/try-links"
mkdir -p "${T}" "${T}/snaps" || exit 1

# --- fake.sh: Kantoku の README の cmd: の書き方に従う偽の強いモデル
{
  echo '#!/bin/sh'
  printf "T='%s'\n" "${T}"
  cat <<'FAKE'
prompt=$(cat)
case "${prompt}" in
  *KANTOKU_VERIFY_RESULT*)
    for n in target node_modules .tools .tmp out; do
      if [ -d "${n}" ] && ls "${n}/" >/dev/null 2>&1; then
        echo "${n} there" >> "${T}/seen.txt"
      else
        echo "${n} none" >> "${T}/seen.txt"
      fi
    done
    target/release/hello >> "${T}/seen.txt" 2>>"${T}/fake.log"
    mkdir -p .tmp out
    echo copy > .tmp/from-copy
    echo copy > out/from-copy
    draft=$(printf '%s\n' "${prompt}" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
    mkdir -p "$(dirname "${draft}")"
    { echo '#!/usr/bin/env bash'
      printf '%s\n' "${prompt}" | grep -E '^# (daihon-check|def-hash):' | head -n 2
      echo 'target/release/hello | grep -qx hi'; } > "${draft}"
    echo 'KANTOKU_VERIFY_RESULT: passed'
    echo 'KANTOKU_VERIFY_SUMMARY: fake: 通った' ;;
  *)
    echo 'KANTOKU_SUMMARY: fake: 何も変えなかった' ;;
esac
exit 0
FAKE
} > "${T}/fake.sh"
chmod +x "${T}/fake.sh"

rm -rf "${W}" "${T}/seen.txt"

# --- 小さな v2 の台本
mkdir -p "${W}/daihon/personas" "${W}/daihon/scenarios" || exit 1
cd "${W}" || exit 1
printf 'script_dir = "daihon"\n' > .daihon.toml
cat > daihon/spec.md <<'X'
---
daihon: 2
project: hello
title: あいさつの試験台
---

# あいさつの試験台

## 目的
`target/release/hello` を実行すると `hi` と出る。
X
cat > daihon/personas/dev.md <<'X'
---
id: dev
name: 開発する人
---

## 人物像
ひとりで小さなプロダクトを開発している。

## 目的
ビルドしたものが動くことを確かめたい。

## 前提知識
- シェルの基本操作は分かる
X
cat > daihon/scenarios.md <<'X'
# シナリオ一覧

## シナリオ
- `hello` [P1] @dev: ビルドしたものを実行すると hi と出る

## メモ
- 試験用の小さな台本
X
cat > daihon/scenarios/hello.md <<'X'
---
id: hello
---

## 概要
ビルドしたものを実行すると `hi` と出る。

## 要件
- r1: `target/release/hello` を実行すると `hi` と出る

## ステップ

### Step 1: hi と出る
- [auto] s1-c1: `target/release/hello` を実行する → `hi` と出る
  - covers: r1
X
printf 'target/\nnode_modules/\n/.tools/\n/.tmp/\n/out/\n' > .gitignore
mkdir -p target/release node_modules/pkg .tools/bin .tmp out || exit 1
printf '#!/bin/sh\necho hi\n' > target/release/hello
chmod +x target/release/hello
printf 'module.exports = 1;\n' > node_modules/pkg/index.js
printf '#!/bin/sh\necho tool\n' > .tools/bin/tool
chmod +x .tools/bin/tool
echo keep > .tmp/keep.txt
echo keep > out/keep.txt
git init -q || exit 1
git add -A || exit 1
git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: commit できない"; exit 1; }

KANTOKU_SNAPSHOT_DIR="${T}/snaps" KANTOKU_STRONG_MODEL="cmd:${T}/fake.sh" kantoku watch --root . --once --scenario hello --force
echo "見張りの終了コード: $?"

fail=0

echo "--- cat seen.txt"
cat "${T}/seen.txt" 2>/dev/null
for line in 'target there' 'node_modules there' '.tools there' '.tmp none' 'out none' 'hi'; do
  grep -qxF "${line}" "${T}/seen.txt" 2>/dev/null || { echo "NG: seen.txt に「${line}」の行が無い"; fail=1; }
done

echo "--- ls -A .tmp out"
ls -A .tmp out
for dir in .tmp out; do
  got="$(ls -A "${dir}" 2>/dev/null)"
  [ "${got}" = "keep.txt" ] || { echo "NG: 作業中のフォルダの ${dir} の中身が keep.txt だけではない: $(printf '%s' "${got}" | tr '\n' ' ')"; fail=1; }
done

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
