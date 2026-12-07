#!/usr/bin/env bash
# daihon-check: stale-on-testbed/s2-c2
# def-hash: sha256:30defd8d44e0a4961a4af93c88b4aac644833cdcc5b10c1ec971af5aa713599a
# 原本の場所を testbed/ に決めた見本で、前の手順（s1-c1・s1-c2・s2-c1）の状態を作り、
# testbed/sample-cli の変更を commit してから daihon status を見る。
# session-start の検証待ちに s1-c1・s1-c2 が出て、理由（testbed/sample-cli）が出ることを確かめる。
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
w="${d}/try-stale-testbed"
cp -R "${examples}/v2" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
mkdir testbed && cp "${examples}/sample-project/sample-cli" testbed/ || { echo "NG: 試験台を写せない"; exit 1; }
# rerun-before-done で決めた書き方（Kantoku の README）: リポジトリのルートの .kantoku-guard.json
printf '{ "original_dirs": ["testbed"] }\n' > .kantoku-guard.json
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
git init -q && git add -A && git commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

# 前の手順（s1-c1）: 見張りで s1-c1・s1-c2 を通ったにしておく
watch_out="$(PATH="${PWD}/testbed:${PATH}" kantoku watch --once --force --no-model --scenario session-start 2>&1)"
echo "${watch_out}"
for c in s1-c1 s1-c2; do
  if ! printf '%s\n' "${watch_out}" | grep -q "session-start/${c}: 通った"; then
    echo "NG: 前の手順の kantoku watch で session-start/${c} が通ったと出ない（前提が作れない）"; exit 1
  fi
done
# 前の手順（s1-c2）: 原本の場所の外にファイルを 1 つ足して commit
echo メモ > notes.txt && git add -A && git commit -qm notes || { echo "NG: notes.txt を commit できない"; exit 1; }
# 前の手順（s2-c1）: 試験台に 1 行足す（kantoku watch は走らせない）
echo '# 足した行' >> testbed/sample-cli || { echo "NG: 試験台に行を足せない"; exit 1; }
daihon status >/dev/null 2>&1

# このチェックの操作: commit してから daihon status
git add -A && git commit -qm testbed || { echo "NG: 試験台の変更を commit できない"; exit 1; }
status_out="$(daihon status 2>&1)"
echo "${status_out}"

block="$(printf '%s\n' "${status_out}" | awk '
  /^  \[[^]]*\] / { inb = ($2 == "session-start") }
  /^[^ ]/ { inb = 0 }
  inb { print }')"
if [ -z "${block}" ]; then
  echo "NG: daihon status に session-start が出ない"; exit 1
fi
ok=0
pending="$(printf '%s\n' "${block}" | grep '検証待ち' || true)"
for c in s1-c1 s1-c2; do
  if ! printf '%s\n' "${pending}" | grep -q -- "${c}"; then
    echo "NG: commit したあとの daihon status で、session-start の検証待ちのチェックとして ${c} が出ない"; ok=1
  fi
done
if ! printf '%s\n' "${block}" | grep -q 'testbed/sample-cli'; then
  echo "NG: commit したあとの daihon status の session-start に、検証待ちの理由（testbed/sample-cli が変わったこと）が出ない"; ok=1
fi
exit "${ok}"
