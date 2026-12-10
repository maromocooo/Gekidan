#!/usr/bin/env bash
# daihon-check: readme-ci-badge/s1-c1
# def-hash: sha256:c7f3d767c7ef0b78b02b060a0da0963f16aa36d4c7b4f62d11743dc6fd021e5e
# Daihon・Kantoku・Sakka の英語と日本語の README の最初の 20 行に、
# main の CI の印（画像＋ワークフローへのリンク）があり、どこにも branch=dev の印が無いことを確かめる。
set -u

fail=0
for repo in Daihon Kantoku Sakka; do
  badge="https://github.com/maromocooo/${repo}/actions/workflows/ci.yml/badge.svg?branch=main"
  link="https://github.com/maromocooo/${repo}/actions/workflows/ci.yml"
  for name in README.md README.ja.md; do
    f="${repo}/${name}"
    if [ ! -f "${f}" ]; then
      echo "NG: ${f} が無い"
      fail=1
      continue
    fi
    head20="$(head -n 20 "${f}")"
    found=0
    # Markdown の形: [![...](BADGE)](LINK)
    if printf '%s\n' "${head20}" | grep -F '![' | grep -qF "](${badge})](${link})"; then
      found=1
    fi
    # HTML の形: <a href="LINK"><img src="BADGE" ...></a>
    if [ "${found}" -eq 0 ] && printf '%s\n' "${head20}" | grep -F "href=\"${link}\"" | grep -qF "src=\"${badge}\""; then
      found=1
    fi
    if [ "${found}" -eq 0 ]; then
      echo "NG: ${f} の最初の 20 行に、${badge} を画像にして ${link} へリンクした行が無い"
      fail=1
    fi
    if grep -qF 'badge.svg?branch=dev' "${f}"; then
      echo "NG: ${f} に badge.svg?branch=dev がある"
      fail=1
    fi
  done
done

exit "${fail}"
