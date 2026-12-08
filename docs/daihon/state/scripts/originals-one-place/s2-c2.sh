#!/usr/bin/env bash
# daihon-check: originals-one-place/s2-c2
# def-hash: sha256:918aa964fdeba1f87b83f0285c26a17d0a52b2ab1a3c9c13a938e66824cbea87
# 前の手順（s2-c1）の状態（原本の場所 testbed/ に下のフォルダとファイルへのリンク、kantoku watch で s1-c1・s1-c2 が通った）を作り、
# testbed/sub/notes.txt に 1 行足して daihon status を見る（kantoku watch は走らせない）。
# session-start の検証待ちに s1-c1・s1-c2 が出て、理由に testbed/sub/notes.txt が出て、testbed/sample-cli・testbed/link は出ないことを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
root="$(pwd)"
examples="${root}/Daihon/examples"
[ -d "${examples}/v2" ] || examples="${HOME}/Gekidan/Daihon/examples"
if [ ! -d "${examples}/v2" ] || [ ! -f "${examples}/sample-project/sample-cli" ]; then
  echo "見本（Daihon/examples）が見つからない"; exit 77
fi
for t in kantoku daihon git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} が見つからない"; exit 77; }
done

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
w="${d}/try-originals-one"
cp -R "${examples}/v2" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
mkdir -p testbed/sub \
  && cp "${examples}/sample-project/sample-cli" testbed/ \
  && echo メモ > testbed/sub/notes.txt \
  && ln -s sample-cli testbed/link \
  || { echo "NG: 試験台を作れない"; exit 1; }
printf '{ "original_dirs": ["testbed"] }\n' > .kantoku-guard.json
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
git init -q && git add -A && git commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

# 前の手順（s2-c1）: 見張りで s1-c1・s1-c2 を通ったにしておく
watch_out="$(PATH="${PWD}/testbed:${PATH}" kantoku watch --once --force --no-model --scenario session-start 2>&1)"
echo "${watch_out}"
for c in s1-c1 s1-c2; do
  if ! printf '%s\n' "${watch_out}" | grep -q "session-start/${c}: 通った"; then
    echo "NG: 前の手順の kantoku watch で session-start/${c} が通ったと出ない（前提が作れない）"; exit 1
  fi
done
daihon status >/dev/null 2>&1

# このチェックの操作（kantoku watch は走らせない）
echo 足した >> testbed/sub/notes.txt || { echo "NG: testbed/sub/notes.txt に足せない"; exit 1; }
status_out="$(daihon status 2>&1)"
echo "${status_out}"

block="$(printf '%s\n' "${status_out}" | awk '
  /^  \[[^]]*\] / { inb = ($2 == "session-start") }
  /^[^ ]/ { inb = 0 }
  inb { print }')"
if [ -z "${block}" ]; then
  echo "NG: daihon status に session-start が出ない"; exit 1
fi
pending="$(printf '%s\n' "${block}" | grep '検証待ち' || true)"
ok=0
for c in s1-c1 s1-c2; do
  if ! printf '%s\n' "${pending}" | grep -q -- "${c}"; then
    echo "NG: daihon status で session-start の検証待ちのチェックとして ${c} が出ない"; ok=1
  fi
done
if ! printf '%s\n' "${pending}" | grep -q 'testbed/sub/notes\.txt'; then
  echo "NG: session-start の検証待ちの理由に testbed/sub/notes.txt が出ない"; ok=1
fi
for f in testbed/sample-cli testbed/link; do
  if printf '%s\n' "${pending}" | grep -q -F -- "${f}"; then
    echo "NG: session-start の検証待ちの理由に ${f} が出る（変わっていないのに検証待ちの理由になっている）"; ok=1
  fi
done
exit "${ok}"
