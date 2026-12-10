#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s3-c1
# def-hash: sha256:bd42fbaeaa9286662ffadf3f2057725339f172dc35e13b7e9199a7288c1d447d
# 3 つの README の最初の 20 行に、自分のリポジトリの ci.yml の印（branch=main）があり、
# どこにも badge.svg?branch=dev が無いことを確かめる。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
for repo in Kantoku Daihon Sakka; do
  f="${repo}/README.md"
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  head -n 20 "${f}" > "${d}/${repo}.head"
  url="https://github\.com/[^/)\"' ]+/${repo}/actions/workflows/ci\.yml/badge\.svg"
  # 画像（Markdown の ![..](URL) か <img src="URL">）として書かれている印
  img_md="!\[[^]]*\]\(${url}"
  img_html="<img[^>]*src=[\"']?${url}"
  if ! grep -Eq "${img_md}|${img_html}" "${d}/${repo}.head"; then
    echo "NG: ${f} の最初の 20 行に、${repo} の actions/workflows/ci.yml/badge.svg を指す画像が無い"
    fail=1
    continue
  fi
  if ! grep -E "${img_md}|${img_html}" "${d}/${repo}.head" | grep -Eq "${url}\?([^)\"' ]*&)?branch=main([^A-Za-z0-9_./-]|$)"; then
    echo "NG: ${f} の印に branch=main が付いていない"
    fail=1
  fi
  if grep -Fq 'badge.svg?branch=dev' "${f}"; then
    echo "NG: ${f} に badge.svg?branch=dev がある"
    fail=1
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 3 つの README に ci.yml の印（branch=main）があり、branch=dev の印は無い"
exit 0
