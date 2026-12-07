#!/usr/bin/env bash
# daihon-check: portable-scripts/s3-c1
# def-hash: sha256:03842c34101eb74f7ce06cb9287a1aab22fb6e23d0c410903abda3b85026fc15
# daihon status --json で browser-view・real-check-once・recheck-before-merge を読み、
# ページを文字にする道具を置き換えたチェック（sed -e 's/<[^>]*>/ /g' を使うもの）が
# どれも「通った」で記録の by が script、3 つのシナリオに検証待ち（定義が変わった）が無いことを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからないので確かめられない" >&2
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからないので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! daihon status --json > "${d}/status.json" 2> "${d}/status.err"; then
  echo "NG: daihon status --json が失敗した: $(head -n 1 "${d}/status.err")"
  exit 1
fi

scen='["browser-view","real-check-once","recheck-before-merge"]'
ng=0

# 3 つのシナリオがあること
missing="$(jq -r --argjson s "${scen}" '$s[] as $id | select([.scenarios[].id] | index($id) | not) | $id' "${d}/status.json")"
if [ -n "${missing}" ]; then
  echo "NG: daihon status にシナリオが無い: $(echo ${missing})"
  exit 1
fi

# ページを文字にする道具を置き換えたチェック（sed でタグを消して文字にするもの）
jq -r --argjson s "${scen}" '
  .scenarios[] | select(.id as $i | $s | index($i)) | .id as $sid
  | .steps[].checks[]
  | select(.text | test("sed[^`]*<\\[\\^>\\]\\*>"))
  | [$sid, .id, (.status // "-"), (.record.by // "-")] | @tsv
' "${d}/status.json" > "${d}/replaced.tsv"

count="$(wc -l < "${d}/replaced.tsv" | tr -d ' ')"
if [ "${count}" -eq 0 ]; then
  echo "NG: 3 つのシナリオに、ページを文字にする道具を置き換えたチェックが 1 つも無い"
  exit 1
fi

while IFS="$(printf '\t')" read -r sid cid st by; do
  if [ "${st}" != "passed" ]; then
    echo "NG: 置き換えたチェック ${sid}/${cid} が「通った」でない（状態: ${st}）"
    ng=1
  elif [ "${by}" != "script" ]; then
    echo "NG: 置き換えたチェック ${sid}/${cid} の記録の by が script でない（by: ${by}）"
    ng=1
  else
    echo "ok: ${sid}/${cid} は通った（by: script）"
  fi
done < "${d}/replaced.tsv"

# 検証待ち（定義が変わった）のチェックが無いこと
stale="$(jq -r --argjson s "${scen}" '
  .scenarios[] | select(.id as $i | $s | index($i)) | .id as $sid
  | .steps[].checks[] | select(.status == "stale") | "\($sid)/\(.id)"
' "${d}/status.json")"
if [ -n "${stale}" ]; then
  echo "NG: 検証待ち（定義が変わった）のチェックがある: $(echo ${stale})"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "通った: 置き換えたチェック ${count} 個がどれも通った（by: script）で、検証待ちのチェックは無い"
exit 0
