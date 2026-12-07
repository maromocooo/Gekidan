#!/usr/bin/env bash
# daihon-check: stale-on-testbed/s3-c1
# def-hash: sha256:c5162aedf0f768d8bd2c4e5db6db5fd223cd43a0859749b76cbce67080673944
# 原本の場所を testbed/ に決めた見本で、前の手順（s1-c1〜s2-c3）の状態を作ってから、
# --force なしの kantoku watch で session-start の s1-c1・s1-c2 が飛ばされずに
# 再実行用スクリプトで確かめ直されて通ったと出ること、そのあとの daihon status で
# session-start の検証待ちに s1-c1・s1-c2 が出ないことを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
root="$(pwd)"
examples="${root}/Daihon/examples"
[ -d "${examples}/v2" ] || examples="${HOME}/Gekidan/Daihon/examples"
if [ ! -d "${examples}/v2" ] || [ ! -f "${examples}/sample-project/sample-cli" ]; then
  echo "見本（Daihon/examples）が見つからない"; exit 77
fi
for t in kantoku daihon git sed awk jq; do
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

state="daihon/state/scenarios/session-start.json"
hist_len() { jq -r --arg c "$1" '(.checks[$c].history // []) | length' "${state}" 2>/dev/null || echo 0; }
before_c1="$(hist_len s1-c1)"
before_c2="$(hist_len s1-c2)"

# このチェックの操作（--force は付けない）
watch_out="$(PATH="${PWD}/testbed:${PATH}" kantoku watch --once --no-model --scenario session-start 2>&1)"
echo "${watch_out}"
status_out="$(daihon status 2>&1)"
echo "${status_out}"

ok=0
for c in s1-c1 s1-c2; do
  # 飛ばさずに確かめて、通ったと出る
  if ! printf '%s\n' "${watch_out}" | grep -q "session-start/${c}: 通った"; then
    echo "NG: kantoku watch で session-start/${c} が通ったと出ない（飛ばされたか落ちた）"; ok=1
  fi
done
# 再実行用スクリプトで確かめ直した記録（この見張りで新しく付いた記録が script によるもの）
for pair in "s1-c1:${before_c1}" "s1-c2:${before_c2}"; do
  c="${pair%%:*}"; before="${pair#*:}"
  after="$(hist_len "${c}")"
  if [ "${after}" -le "${before}" ]; then
    echo "NG: kantoku watch のあと session-start/${c} に新しい記録が付かない（確かめ直していない）"; ok=1; continue
  fi
  rec="$(jq -r --arg c "${c}" '.checks[$c].result | "\(.state) \(.by) \(.evidence.script // "")"' "${state}" 2>/dev/null)"
  case "${rec}" in
    "passed script "*"session-start/${c}.sh") : ;;
    *) echo "NG: session-start/${c} の新しい記録が再実行用スクリプトで通ったものでない（記録: ${rec}）"; ok=1 ;;
  esac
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
