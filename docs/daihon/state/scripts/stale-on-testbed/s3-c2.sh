#!/usr/bin/env bash
# daihon-check: stale-on-testbed/s3-c2
# def-hash: sha256:008cfe26386b1e0d29f2f979891a97f71548f859da704ecfa63a15453af03bae
# 原本の場所を testbed/ に決めた見本で、前の手順（s1-c1〜s3-c1）の状態を作ってから、
# 試験台を何をしても落ちるものに置き換えて commit し、
# 1 回目の daihon status で session-start の検証待ちに s1-c1・s1-c2 が出ること、
# kantoku watch で s1-c1 が落ちたと出ること、
# 2 回目の daihon status で session-start が「止まっている」と出ることを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
root="$(pwd)"
examples="${root}/Daihon/examples"
[ -d "${examples}/v2" ] || examples="${HOME}/Gekidan/Daihon/examples"
if [ ! -d "${examples}/v2" ] || [ ! -f "${examples}/sample-project/sample-cli" ]; then
  echo "見本（Daihon/examples）が見つからない"; exit 77
fi
for t in kantoku daihon git sed awk grep; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} が見つからない"; exit 77; }
done

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
w="${d}/try-stale-testbed"
cp -R "${examples}/v2" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
mkdir testbed && cp "${examples}/sample-project/sample-cli" testbed/ || { echo "NG: 試験台を写せない"; exit 1; }
# rerun-before-done で決めた書き方（Kantoku の README）: リポジトリのルートの .kantoku-guard.json
printf '{ "original_dirs": ["testbed"] }\n' > .kantoku-guard.json
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
git init -q && git add -A && git commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

# 前の手順（s1-c1）: 見張りで s1-c1・s1-c2 を通ったにしておく
pre_out="$(PATH="${PWD}/testbed:${PATH}" kantoku watch --once --force --no-model --scenario session-start 2>&1)"
for c in s1-c1 s1-c2; do
  if ! printf '%s\n' "${pre_out}" | grep -q "session-start/${c}: 通った"; then
    echo "${pre_out}"
    echo "NG: 前の手順の kantoku watch で session-start/${c} が通ったと出ない（前提が作れない）"; exit 1
  fi
done
daihon status >/dev/null 2>&1
# 前の手順（s1-c2）: 原本の場所の外にファイルを 1 つ足して commit
echo メモ > notes.txt && git add -A && git commit -qm notes || { echo "NG: notes.txt を commit できない"; exit 1; }
daihon status >/dev/null 2>&1
# 前の手順（s2-c1）: 試験台に 1 行足す（kantoku watch は走らせない）
echo '# 足した行' >> testbed/sample-cli || { echo "NG: 試験台に行を足せない"; exit 1; }
daihon status >/dev/null 2>&1
# 前の手順（s2-c2）: commit してから daihon status
git add -A && git commit -qm testbed || { echo "NG: 試験台の変更を commit できない"; exit 1; }
daihon status >/dev/null 2>&1
# 前の手順（s2-c3）: ページを書き出してタグを外す
daihon view --out view.html >/dev/null 2>&1 && sed -e 's/<[^>]*>//g' view.html > view.txt
# 前の手順（s3-c1）: --force なしの見張りで確かめ直してから daihon status
PATH="${PWD}/testbed:${PATH}" kantoku watch --once --no-model --scenario session-start >/dev/null 2>&1
daihon status >/dev/null 2>&1

# session-start の段だけを抜き出す
ss_block() {
  printf '%s\n' "$1" | awk '
    /^  \[[^]]*\] / { inb = ($2 == "session-start") }
    /^[^ ]/ { inb = 0 }
    inb { print }'
}

# このチェックの操作: 試験台を、何をしても落ちるものに置き換えて commit し、daihon status
printf '#!/bin/sh\necho broken >&2\nexit 1\n' > testbed/sample-cli \
  && git add -A && git commit -qm broken || { echo "NG: 試験台の置き換えを commit できない"; exit 1; }
status1="$(daihon status 2>&1)"
echo "${status1}"
watch_out="$(PATH="${PWD}/testbed:${PATH}" kantoku watch --once --no-model --scenario session-start 2>&1)"
echo "${watch_out}"
status2="$(daihon status 2>&1)"
echo "${status2}"

ok=0
# 1 回目の daihon status: session-start の検証待ちに s1-c1 と s1-c2 が出る
block1="$(ss_block "${status1}")"
if [ -z "${block1}" ]; then
  echo "NG: 1 回目の daihon status に session-start が出ない"; ok=1
fi
pending1="$(printf '%s\n' "${block1}" | grep '検証待ち' || true)"
for c in s1-c1 s1-c2; do
  if ! printf '%s\n' "${pending1}" | grep -q -- "${c}"; then
    echo "NG: 1 回目の daihon status で session-start の検証待ちのチェックとして ${c} が出ない"; ok=1
  fi
done

# kantoku watch: s1-c1 が落ちたと出る
if ! printf '%s\n' "${watch_out}" | grep -q "session-start/s1-c1: 落ちた"; then
  echo "NG: kantoku watch で session-start/s1-c1 が落ちたと出ない"; ok=1
fi

# 2 回目の daihon status: session-start が「止まっている」と出る
block2="$(ss_block "${status2}")"
if ! printf '%s\n' "${block2}" | head -n 1 | grep -q '止まっている'; then
  echo "NG: 2 回目の daihon status で session-start が「止まっている」と出ない"; ok=1
fi
exit "${ok}"
