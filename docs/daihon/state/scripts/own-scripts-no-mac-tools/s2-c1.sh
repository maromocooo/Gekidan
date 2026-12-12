#!/usr/bin/env bash
# daihon-check: own-scripts-no-mac-tools/s2-c1
# def-hash: sha256:5be9ed8e43698a3d328f2fe3fd9b62a71ada87e93d46bb033cf0b9827adb93be
# リポジトリのルートで daihon status --json を実行し、browser-view の
# 自動の確認がどれも「通った」で by が script、検証待ち（stale）が無く、
# 人の確認 s4-c1・s4-c2・s4-c3 も検証待ちでないことを確かめる。
set -u

if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が PATH に無いので実行できない" >&2
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が PATH に無いので実行できない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

daihon status --json > "${d}/status.json" 2> "${d}/status.err"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon status --json が終了コード ${code} で終わった: $(head -n 1 "${d}/status.err")"
  exit 1
fi

if ! jq -e '.scenarios[] | select(.id == "browser-view")' "${d}/status.json" >/dev/null 2>&1; then
  echo "NG: daihon status --json に browser-view が無い"
  exit 1
fi

jq -r '.scenarios[] | select(.id == "browser-view") | .steps[] | .checks[]
  | [.id, .mode, (.status // "-"), (.record.by // "-")] | @tsv' \
  "${d}/status.json" > "${d}/checks.tsv"

if [ ! -s "${d}/checks.tsv" ]; then
  echo "NG: browser-view にチェックが 1 つも無い"
  exit 1
fi

fail=0

# 自動の確認: どれも passed で by が script
bad_auto="$(awk -F'\t' '$2 == "auto" && ($3 != "passed" || $4 != "script") { printf "%s(%s,by=%s) ", $1, $3, $4 }' "${d}/checks.tsv")"
n_auto="$(awk -F'\t' '$2 == "auto"' "${d}/checks.tsv" | wc -l | tr -d ' ')"
if [ "${n_auto}" -eq 0 ]; then
  echo "NG: browser-view に自動の確認が 1 つも無い"
  fail=1
elif [ -n "${bad_auto}" ]; then
  n_bad="$(printf '%s' "${bad_auto}" | wc -w | tr -d ' ')"
  echo "NG: browser-view の自動の確認のうち「通った・by=script」でないものが ${n_bad} 個ある: ${bad_auto}"
  fail=1
fi

# 検証待ち（定義が変わった = stale）のチェックが無い
stale="$(awk -F'\t' '$3 == "stale" { printf "%s ", $1 }' "${d}/checks.tsv")"
if [ -n "${stale}" ]; then
  echo "NG: browser-view に検証待ち（stale）のチェックがある: ${stale}"
  fail=1
fi

# 人の確認 s4-c1・s4-c2・s4-c3 が検証待ちでない
for id in s4-c1 s4-c2 s4-c3; do
  st="$(awk -F'\t' -v id="${id}" '$1 == id { print $3 }' "${d}/checks.tsv")"
  if [ -z "${st}" ]; then
    echo "NG: browser-view に人の確認 ${id} が無い"
    fail=1
  elif [ "${st}" = "stale" ]; then
    echo "NG: 人の確認 ${id} が検証待ち（stale）になっている"
    fail=1
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: browser-view の自動の確認 ${n_auto} 個はどれも passed・by=script、検証待ち無し、s4-c1〜c3 も検証待ちでない"
exit 0
