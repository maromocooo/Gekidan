#!/usr/bin/env bash
# daihon-check: readme-ci-badge/s1-c2
# def-hash: sha256:a13679945ddadaeb82c1ac52c8c7a00faabdad4038b784b9e7c363fc3e79023c
# Gekidan の README.md と README.ja.md の最初の 10 行に、quick-start.yml と gekidan.yml の
# main の印（画像）がワークフローの画面へのリンクとしてあり、どこにも badge.svg?branch=dev が無いことを確かめる。
set -u

base="https://github.com/maromocooo/Gekidan/actions/workflows"
fail=0

# 正規表現用に . と ? と / を逃がす
esc() {
  printf '%s' "${1}" | sed -e 's/[].[?*+^$(){}|\\/]/\\&/g'
}

for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  head10="$(head -n 10 "${f}")"
  for wf in quick-start.yml gekidan.yml; do
    img="${base}/${wf}/badge.svg?branch=main"
    link="${base}/${wf}"
    ei="$(esc "${img}")"
    el="$(esc "${link}")"
    # Markdown: [![alt](IMG)](LINK)  /  HTML: <a href="LINK"><img src="IMG" ...></a>
    md="\[!\[[^]]*\]\(${ei}( \"[^\"]*\")?\)\]\(${el}( \"[^\"]*\")?\)"
    html="<a[^>]*href=[\"']${el}[\"'][^>]*>[[:space:]]*<img[^>]*src=[\"']${ei}[\"']"
    if ! printf '%s\n' "${head10}" | grep -Eq -e "${md}" -e "${html}"; then
      echo "NG: ${f} の最初の 10 行に、${wf} の main の印（${img} を画像にして ${link} へリンクしたもの）が無い"
      fail=1
    fi
  done
  if grep -Fq 'badge.svg?branch=dev' "${f}"; then
    echo "NG: ${f} に badge.svg?branch=dev がある"
    fail=1
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: README.md と README.ja.md の先頭に quick-start.yml と gekidan.yml の main の印がある"
exit 0
