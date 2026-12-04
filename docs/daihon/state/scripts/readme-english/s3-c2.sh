#!/usr/bin/env bash
# daihon-check: readme-english/s3-c2
# def-hash: sha256:7e67616617a88fe169663ba7c6838559a07f4d31da05e58c5c20fe23ec4897d1
# README.md（リポジトリのルート）に、まだ若いプロジェクトであること・確かめ済みの所と
# まだ確かめていない所があることが英語で書いてあり、Gekidan 自身の台本（docs/daihon/）で
# 進み具合を見るコマンド（daihon status か daihon view）が書いてあるかを確かめる。
set -u

f="README.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

fail=0
ok() { echo "OK: $1"; }
ng() { echo "NG: $1"; fail=1; }

# 1. まだ若いプロジェクトであること（英語）
if grep -Eiq '(young|early[- ]stage|early days|experimental|alpha|new) project|project is (still )?(young|new|early|experimental)' "${f}"; then
  ok "若いプロジェクトであることが英語で書いてある: $(grep -Eio '[^.]*(young|early[- ]stage|early days|experimental|alpha)[^.]*' "${f}" | head -n 1)"
else
  ng "まだ若いプロジェクトであることが英語で書いていない"
fi

# 2. 確かめ済みの所があること（英語）
if grep -Eiq '(some|parts?|things?)[^.]*(are|is|have been|has been)[^.]*(verified|checked|tested|confirmed)' "${f}"; then
  ok "確かめ済みの所があることが英語で書いてある"
else
  ng "確かめ済みの所があることが英語で書いていない"
fi

# 3. まだ確かめていない所があること（英語）
if grep -Eiq '(not (yet )?(been )?(verified|checked|tested|confirmed)|unverified|untested|not [a-z ]*verified yet)' "${f}"; then
  ok "まだ確かめていない所があることが英語で書いてある"
else
  ng "まだ確かめていない所があることが英語で書いていない"
fi

# 4. Gekidan 自身の台本（docs/daihon/）への言及
if grep -q 'docs/daihon' "${f}"; then
  ok "docs/daihon が書いてある"
else
  ng "Gekidan 自身の台本（docs/daihon/）が書いていない"
fi

# 5. 進み具合を見るコマンド（daihon status か daihon view）
if grep -Eq '(^|[^A-Za-z0-9_-])daihon (status|view)([^A-Za-z0-9_-]|$)' "${f}"; then
  ok "進み具合を見るコマンドが書いてある: $(grep -Eo 'daihon (status|view)' "${f}" | sort -u | tr '\n' ' ')"
else
  ng "daihon status も daihon view も書いていない"
fi

exit "${fail}"
