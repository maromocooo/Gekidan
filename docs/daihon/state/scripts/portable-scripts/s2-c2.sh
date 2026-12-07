#!/usr/bin/env bash
# daihon-check: portable-scripts/s2-c2
# def-hash: sha256:47c20cab028b232dad9e2fd728023ce6623d72e4801cea5cee21956b7125e4dd
# docs/daihon/state/scripts を macOS にしかない道具の名前で grep -rlE し、出たスクリプトの
# どれもが、その道具が最初に出てくる行より前に「OS を確かめて（uname / OSTYPE で Darwin を見て）
# macOS でないときに理由を標準エラーに出して exit 77 する」行を持っていることを確かめる。
# カレントディレクトリはリポジトリ（Gekidan）のルート。何も書き換えない。
set -uo pipefail

PAT='osascript|pbcopy|pbpaste|sw_vers|plutil|launchctl|mdfind|ditto|date -j|stat -f'
DIR="docs/daihon/state/scripts"

if [ ! -d "${DIR}" ]; then
  echo "NG: ${DIR} が無い"
  exit 1
fi

hits="$(grep -rlE "${PAT}" "${DIR}")"
code=$?
if [ "${code}" -eq 1 ]; then
  echo "macOS にしかない道具を使うスクリプトは出なかった（確かめる対象なし）"
  exit 0
fi
if [ "${code}" -ne 0 ]; then
  echo "NG: grep が終了コード ${code} で失敗した"
  exit 1
fi

# 1 つのスクリプトについて、最初に道具が出る行より前に OS の門があるかを調べる。
# 門: uname か OSTYPE を見ていて Darwin/darwin と比べている行から 6 行以内（道具の行より前）に、
#     標準エラーへの出力（>&2）と exit 77 がある。exit 77 を持つ関数（定義の行に >&2 と exit 77）を
#     呼ぶ形も認める。
has_guard() {
  local f="$1" first
  first="$(grep -nE "${PAT}" "${f}" | head -n 1 | cut -d: -f1)"
  [ -n "${first}" ] || return 1
  awk -v first="${first}" '
    NR >= first { exit }
    { line[NR] = $0 }
    /^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*\(\)[[:space:]]*\{.*>&2.*exit 77/ {
      fn = $0
      sub(/^[[:space:]]*/, "", fn)
      sub(/[[:space:]]*\(\).*$/, "", fn)
      skipfn[fn] = 1
    }
    END {
      last = (first - 1 < NR) ? first - 1 : NR
      for (i = 1; i <= last; i++) {
        l = line[i]
        if (l ~ /^[[:space:]]*#/) continue
        if (l !~ /uname|OSTYPE/) continue
        win = ""
        for (j = i; j <= last && j <= i + 6; j++) win = win "\n" line[j]
        if (win !~ /[Dd]arwin/) continue
        if (win ~ />&2/ && win ~ /exit 77/) { found = 1; break }
        for (fn in skipfn) {
          if (index(win, fn) > 0) { found = 1; break }
        }
        if (found) break
      }
      exit(found ? 0 : 1)
    }
  ' "${f}"
}

bad=""
n=0
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  n=$((n + 1))
  if has_guard "${f}"; then
    echo "ok: ${f}"
  else
    first="$(grep -nE "${PAT}" "${f}" | head -n 1)"
    echo "門なし: ${f}（最初に出る行 ${first%%:*}）" >&2
    bad="${bad} ${f}"
  fi
done <<< "${hits}"

if [ -n "${bad}" ]; then
  echo "NG: macOS 専用の道具が出るのに、その前に OS を確かめて exit 77 する行が無いスクリプトがある:${bad}"
  exit 1
fi

echo "出た ${n} 本のスクリプトは、どれも道具より前に OS を確かめて exit 77 する行を持っている"
exit 0
