#!/usr/bin/env bash
# daihon-check: portable-scripts/s1-c1
# def-hash: sha256:f68be740f66ef24e0c79c49859bcb2b2e9b2dad48ad66384a67b09f3e2ef28fa
# Sakka の公開版（origin/main）のスキルに、OS に依存するコマンドを避けることと、
# 使うときは別の OS では終了コード 77 で抜けることが書いてあるかを確かめる。
set -u

repo="${HOME}/Gekidan/Sakka"
if [ ! -d "${repo}" ]; then
  echo "Sakka のリポジトリ（~/Gekidan/Sakka）が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! git -C "${repo}" fetch -q origin; then
  echo "origin から fetch できない（ネットワークが無い？）ので確かめられない" >&2
  exit 77
fi

if ! git -C "${repo}" show origin/main:skills/sakka/SKILL.md > "${d}/skill.md" 2>"${d}/err"; then
  echo "NG: origin/main に skills/sakka/SKILL.md が無い: $(head -n 1 "${d}/err")"
  exit 1
fi

ok=0
# 1) OS に依存する（macOS 専用など）コマンドを避ける、という決まり
if grep 'OS' "${d}/skill.md" | grep -E '依存|専用|にしかない' | grep -q '避'; then
  :
else
  echo "NG: SKILL.md（origin/main）に、OS に依存するコマンドを避ける決まりが書いていない"
  ok=1
fi

# 2) 使うときは別の OS では終了コード 77 で抜ける、という決まり
if grep '77' "${d}/skill.md" | grep -qE 'OS|終了コード|exit'; then
  :
else
  echo "NG: SKILL.md（origin/main）に、別の OS では終了コード 77 で抜ける決まりが書いていない"
  ok=1
fi

exit "${ok}"
