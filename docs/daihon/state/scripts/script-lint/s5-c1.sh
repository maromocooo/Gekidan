#!/usr/bin/env bash
# daihon-check: script-lint/s5-c1
# def-hash: sha256:82974dc39ca73d9c0b469f9ea6352c99ef9458d3f042d202d8ca481a7bec2715
# Kantoku の README に、置く前の時間の上限（既定 60 秒）・1 個ごとの時間の上限（既定の秒数）・
# 本物のモデルを呼ぶスクリプトの印と、印のあるものは 1 回だけ走らせることが書かれているかを見る。
set -uo pipefail

readme="Kantoku/README.md"
if [ ! -f "${readme}" ]; then
  echo "${readme} がありません" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
# 英語・日本語どちらで書かれていても拾えるよう、小文字にした写しを 1 行ずつ見る
tr '[:upper:]' '[:lower:]' < "${readme}" > "${d}/readme.txt"

fail=0

# 時間の上限の話をしている行
timeout_re='timeout|time limit|time-limit|時間の上限|時間切れ'
# 設定のしかた（設定名・環境変数・設定ファイルの鍵などをコードで書いている）
setting_re='`[^`]+`'

# 1) 置く前に 2 回走らせるときの時間の上限: 設定のしかたと既定の 60 秒
pre_re='before (it is |they are |a script is |the script is )?(plac|replac|kept|stor)|twice|two runs|run (it )?two times|置く前|2 回走らせ|二回|続けて 2 回'
if grep -E "${timeout_re}" "${d}/readme.txt" | grep -E "${pre_re}" | grep -E "${setting_re}" \
   | grep -Eq '(^|[^0-9])60 ?(s|sec|secs|seconds|秒)([^a-z]|$)'; then
  echo "ok: 置く前の時間の上限の設定と既定の 60 秒がある"
else
  echo "落ち: 置く前に 2 回走らせるときの時間の上限の設定のしかたと既定の 60 秒が書かれていない" >&2
  fail=1
fi

# 2) 再実行用スクリプト 1 個ごとの時間の上限: 設定のしかたと既定の秒数
per_re='per[- ]script|each (re-run )?script|every (re-run )?script|each run|1 個ごと|一つごと|1 つごと|スクリプトごと'
if grep -E "${timeout_re}" "${d}/readme.txt" | grep -E "${per_re}" | grep -E "${setting_re}" \
   | grep -Eq '(^|[^0-9])[0-9]+ ?(s|sec|secs|seconds|秒)([^a-z]|$)'; then
  echo "ok: 1 個ごとの時間の上限の設定と既定の秒数がある"
else
  echo "落ち: 再実行用スクリプト 1 個ごとの時間の上限の設定のしかたと既定の秒数が書かれていない" >&2
  fail=1
fi

# 3) 本物のモデルを呼ぶスクリプトの印の書き方と、印のあるスクリプトは 1 回だけ走らせること
real_re='real model|actual model|本物のモデル'
mark_re='mark|marker|印'
once_re='only once|run once|runs once|run a single time|just once|once only|not twice|1 回だけ|一回だけ'
if grep -E "${real_re}" "${d}/readme.txt" | grep -E "${mark_re}" | grep -E "${setting_re}" | grep -Eq "${once_re}"; then
  echo "ok: 本物のモデルを呼ぶスクリプトの印の書き方と、1 回だけ走らせることがある"
else
  # 印の書き方と 1 回だけの話が別の行に分かれていても拾う
  if grep -E "${real_re}" "${d}/readme.txt" | grep -E "${mark_re}" | grep -Eq "${setting_re}" \
     && grep -E "${real_re}|${mark_re}" "${d}/readme.txt" | grep -Eq "${once_re}"; then
    echo "ok: 本物のモデルを呼ぶスクリプトの印の書き方と、1 回だけ走らせることがある"
  else
    echo "落ち: 本物のモデルを呼ぶスクリプトに付ける印の書き方と、印のあるスクリプトは 1 回だけ走らせることが書かれていない" >&2
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "README に時間の上限と本物のモデルの印の説明が足りない" >&2
  exit 1
fi
echo "README に必要な説明がそろっている"
exit 0
