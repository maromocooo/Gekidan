#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s3-c1
# def-hash: sha256:845acd6fbe0206ac466bfdb0c63b27c332bf8b02d1f7843904c9b0d5c21b46f2
# Kantoku・Daihon（origin/dev）と Sakka（origin/main）の README の最初の 10 行に、
# 自分のリポジトリの ci.yml の印（branch= 付き）を指す画像があるかを確かめる。
set -u

base="${HOME}/Gekidan"
fail=0

for spec in "Kantoku:dev" "Daihon:dev" "Sakka:main"; do
  name="${spec%%:*}"
  br="${spec##*:}"
  repo="${base}/${name}"
  if ! git -C "${repo}" rev-parse --git-dir >/dev/null 2>&1; then
    echo "この環境には ${name} のリポジトリが無い"
    exit 77
  fi
  url="$(git -C "${repo}" remote get-url origin 2>/dev/null || true)"
  slug="$(printf '%s\n' "${url}" | sed -E 's#^.*github\.com[:/]+##; s#\.git$##; s#/$##')"
  if [ -z "${slug}" ] || [ "${slug}" = "${url}" ]; then
    echo "NG: ${name} の origin の URL から GitHub の所有者と名前を取れない"
    fail=1
    continue
  fi
  if ! readme="$(git -C "${repo}" show "origin/${br}:README.md" 2>/dev/null)"; then
    echo "NG: ${name} の origin/${br}:README.md を読めない"
    fail=1
    continue
  fi
  head10="$(printf '%s\n' "${readme}" | head -n 10)"
  slug_re="$(printf '%s' "${slug}" | sed 's/[.[\*^$+?(){}|]/\\&/g')"
  badge_re="github\.com/${slug_re}/actions/workflows/ci\.yml/badge\.svg"
  # 画像（Markdown の ![..](..) か <img> / srcset）として、自分のリポジトリの印を指す行
  img_lines="$(printf '%s\n' "${head10}" | grep -E "${badge_re}" | grep -E '!\[|<img|srcset' || true)"
  if [ -z "${img_lines}" ]; then
    echo "NG: ${name} の README（origin/${br}）の最初の 10 行に ${slug} の actions/workflows/ci.yml/badge.svg を指す画像が無い"
    fail=1
    continue
  fi
  if ! printf '%s\n' "${img_lines}" | grep -Eq "${badge_re}\?([^ )\"']*&)?branch=${br}([&)\"' ]|\$)"; then
    echo "NG: ${name} の README（origin/${br}）の印に branch=${br} が付いていない: $(printf '%s\n' "${img_lines}" | head -n 1)"
    fail=1
    continue
  fi
  echo "ok: ${name} の README の最初の 10 行に branch=${br} の印がある"
done

exit "${fail}"
