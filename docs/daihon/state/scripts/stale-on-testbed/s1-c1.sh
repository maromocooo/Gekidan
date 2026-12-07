#!/usr/bin/env bash
# daihon-check: stale-on-testbed/s1-c1
# def-hash: sha256:82da265a7babe019c81ecf77f4e2ede618e539232c2b728f2401dff0e8c3c259
# 原本の場所を testbed/ に決めた（.kantoku-guard.json）見本で、kantoku watch のあと
# session-start の s1-c1・s1-c2 が通り、daihon status で検証待ちに出ないことを確かめる。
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

watch_out="$(PATH="${PWD}/testbed:${PATH}" kantoku watch --once --force --no-model --scenario session-start 2>&1)"
echo "${watch_out}"
status_out="$(daihon status 2>&1)"
echo "${status_out}"

ok=0
for c in s1-c1 s1-c2; do
  if ! printf '%s\n' "${watch_out}" | grep -q "session-start/${c}: 通った"; then
    echo "NG: kantoku watch で session-start/${c} が通ったと出ない"; ok=1
  fi
done

block="$(printf '%s\n' "${status_out}" | awk '
  /^  \[[^]]*\] / { inb = ($2 == "session-start") }
  /^[^ ]/ { inb = 0 }
  inb { print }')"
if [ -z "${block}" ]; then
  echo "NG: daihon status に session-start が出ない"; ok=1
fi
pending="$(printf '%s\n' "${block}" | grep '検証待ち' || true)"
for c in s1-c1 s1-c2; do
  if printf '%s\n' "${pending}" | grep -q -- "${c}"; then
    echo "NG: daihon status で session-start の検証待ちに ${c} が出る"; ok=1
  fi
done
exit "${ok}"
