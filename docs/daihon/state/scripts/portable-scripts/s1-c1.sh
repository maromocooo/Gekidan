#!/usr/bin/env bash
# daihon-check: portable-scripts/s1-c1
# def-hash: sha256:21c9a99a69be75069b9518df816585d4afbfd269f289cb3816d4fbddf4a04ddb
# Sakka のスキルの、チェックの書き方の決まりに
# 「OS に依存するコマンドを避ける」と「使うときは別の OS では終了コード 77 で抜ける」があるかを確かめる。
set -u
f="Sakka/skills/sakka/SKILL.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi
rc=0
# OS に依存するコマンドを避ける決まり
if ! grep -F 'OS に依存するコマンド' "${f}" | grep -qF '避け'; then
  echo "NG: ${f} に OS に依存するコマンドを避ける決まりが無い"
  rc=1
fi
# 使うときは別の OS では終了コード 77 で抜ける決まり
if ! grep -F '別の OS' "${f}" | grep -F '77' | grep -qF '抜け'; then
  echo "NG: ${f} に、使うときは別の OS では終了コード 77 で抜ける決まりが無い"
  rc=1
fi
exit "${rc}"
