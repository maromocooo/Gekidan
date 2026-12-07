#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s3-c2
# def-hash: sha256:7fa2721f5c28e130a6beb63d9414808f7b3a8da882ebdb2d91a005854513a824
# Kantoku・Daihon（origin/dev）と Sakka（origin/main）の README にある、自分のリポジトリの
# ci.yml の印の画像を curl -sL で取り、返る SVG の中に passing があるかを確かめる。
# 印の置き場所（最初の 10 行か）と branch= の付き方は s3-c1 で確かめるので、ここでは
# README の中の印のうち、branch=<普段のブランチ> のものを優先して取る。
set -u

for t in git curl; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が無いので確かめられない"
    exit 77
  fi
done

base="${HOME}/Gekidan"
d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
fail=0

for spec in "Kantoku:dev" "Daihon:dev" "Sakka:main"; do
  name="${spec%%:*}"
  br="${spec##*:}"
  repo="${base}/${name}"
  if [ ! -d "${repo}" ]; then
    repo="${name}"
  fi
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
  if ! git -C "${repo}" show "origin/${br}:README.md" >"${d}/${name}.md" 2>/dev/null; then
    echo "NG: ${name} の origin/${br}:README.md を読めない"
    fail=1
    continue
  fi
  slug_re="$(printf '%s' "${slug}" | sed 's/[.[\*^$+?(){}|]/\\&/g')"
  badge_re="https://github\.com/${slug_re}/actions/workflows/ci\.yml/badge\.svg[^] )\"'<>]*"
  grep -oE "${badge_re}" "${d}/${name}.md" | sed 's/&amp;/\&/g' >"${d}/${name}.urls" || true
  if [ ! -s "${d}/${name}.urls" ]; then
    echo "NG: ${name} の README（origin/${br}）に ${slug} の ci.yml の印の画像が無い"
    fail=1
    continue
  fi
  badge="$(grep -E "[?&]branch=${br}(&|\$)" "${d}/${name}.urls" | head -n 1 || true)"
  if [ -z "${badge}" ]; then
    badge="$(head -n 1 "${d}/${name}.urls")"
  fi
  if ! curl -sL -o "${d}/${name}.svg" "${badge}"; then
    echo "${name} の印の画像を取れない（ネットワークに届かない）: ${badge}"
    exit 77
  fi
  if grep -q 'passing' "${d}/${name}.svg"; then
    echo "ok: ${name} の印 ${badge} の SVG に passing がある"
  else
    title="$(grep -oE '<title>[^<]*</title>' "${d}/${name}.svg" | head -n 1 || true)"
    echo "NG: ${name} の印 ${badge} の SVG に passing が無い（${title:-title なし}）"
    fail=1
  fi
done

exit "${fail}"
