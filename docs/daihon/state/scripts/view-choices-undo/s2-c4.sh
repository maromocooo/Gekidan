#!/usr/bin/env bash
# daihon-check: view-choices-undo/s2-c4
# def-hash: sha256:ff2ae4a9737046fce36a34d3c1402dbee0ea0cdb82f595713f643ce764ea2651
# `daihon spec` の 18.5 に、ページのボタンが置いた発見はまだ仕分けられていなければ取り消しで消してよい、という例外があるかを確かめる
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v daihon >/dev/null 2>&1 || { echo "daihon が見つかりません"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

daihon spec > "${d}/spec.txt" 2>"${d}/err.txt" || { echo "NG: daihon spec が失敗しました"; cat "${d}/err.txt"; exit 1; }

# 18.5 の節だけを切り出す（次の見出しまで）
awk '/^#+[ ]*18\.5([^0-9]|$)/{f=1; print; next} f && /^#+[ ]/{f=0} f' "${d}/spec.txt" > "${d}/s185.txt"
if [ ! -s "${d}/s185.txt" ]; then
  echo "NG: daihon spec に 18.5 の節がありません"; exit 1
fi

# 例外の行: 例外・ページ（view --serve）・ボタン・まだ仕分けられていない・取り消し・消してよい がそろう行
line="$(grep '例外' "${d}/s185.txt" | grep 'ボタン' | grep -E 'ページ|view --serve' | grep '仕分け' | grep '取り消' | grep '消してよい' | head -n 1)"
if [ -z "${line}" ]; then
  echo "NG: 18.5 に、ページのボタンが置いた発見をまだ仕分けられていなければ取り消しで消してよい、という例外が見つかりません"
  exit 1
fi
if ! printf '%s\n' "${line}" | grep -qE 'まだ仕分けられていなければ|仕分けられていない'; then
  echo "NG: 例外の行に「まだ仕分けられていなければ」の条件がありません: ${line}"
  exit 1
fi
echo "OK: ${line}"
exit 0
