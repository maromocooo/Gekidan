#!/usr/bin/env bash
# daihon-check: own-scripts-no-mac-tools/s1-c3
# def-hash: sha256:e8db4367b1311f10e3a6acbf9e6951f2ebc537eb7d0f2082b0d69764e37b9b35
# browser-view の再実行用スクリプトで macOS 専用のコマンドを実際に打つものは、
# その前に OS を確かめて macOS でなければ標準エラーに理由を出して exit 77 する
set -u

dir="docs/daihon/state/scripts/browser-view"
pat='osascript|pbcopy|pbpaste|sw_vers|plutil|launchctl|mdfind|ditto|textutil|date -j|stat -f'

if [ ! -d "${dir}" ]; then
  echo "NG: ${dir} が無い"
  exit 1
fi

hits="$(grep -rlE "${pat}" "${dir}")"
rc=$?
if [ "${rc}" -eq 1 ]; then
  # 出たスクリプトが無いので通る
  exit 0
fi
if [ "${rc}" -ne 0 ]; then
  echo "NG: grep が終了コード ${rc} で失敗した"
  exit 1
fi

bad=""
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  # 実際にコマンドとして打っている最初の行を探す
  #  - コメント行・行末コメントは除く
  #  - grep などで名前を文字列として探すだけの行は除く
  #  - `||` で別の OS でも動く書き方へ落ちる行は除く
  first="$(awk -v pat="${pat}" '
    {
      line = $0
      sub(/^[ \t]+/, "", line)
      if (line ~ /^#/) next
      sub(/[ \t]#.*$/, "", line)
      if (line ~ /grep/) next
      if (line ~ /\|\|/) next
      re = "(^|[;&|(`[:space:]])(" pat ")([[:space:]]|$|[;)`])"
      if (line ~ re) { print NR; exit }
    }' "${f}")"
  [ -n "${first}" ] || continue
  # その行より前に OS 判定 + 標準エラー + exit 77 があるか
  guard="$(awk -v n="${first}" '
    NR >= n { exit }
    {
      line = $0
      sub(/^[ \t]+/, "", line)
      if (line ~ /^#/) next
      if (line ~ /uname/ || line ~ /OSTYPE/) seen_os = 1
      if (seen_os && line ~ />&2/) seen_err = 1
      if (seen_os && seen_err && line ~ /exit[ \t]+77/) { print "ok"; exit }
    }' "${f}")"
  if [ "${guard}" != "ok" ]; then
    bad="${bad} ${f}:${first}"
  fi
done <<EOF
${hits}
EOF

if [ -n "${bad}" ]; then
  echo "NG: macOS 専用のコマンドより前に OS を確かめて exit 77 する行が無いスクリプトがある:${bad}"
  exit 1
fi
exit 0
