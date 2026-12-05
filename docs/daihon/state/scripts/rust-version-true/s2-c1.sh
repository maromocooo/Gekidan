#!/usr/bin/env bash
# daihon-check: rust-version-true/s2-c1
# def-hash: sha256:aa2266535f44e7f70d252b32b4fc227fcfc3aec1044a041bff9ac446f7e8de2d
# README（Gekidan・Daihon・Sakka・Kantoku の英日）に要る Rust の版が書いてあるかを確かめる
set -u
export LC_ALL=en_US.UTF-8

fail=0
ng() { echo "NG: $*"; fail=1; }

files="README.md README.ja.md Daihon/README.md Daihon/README.ja.md Sakka/README.md Sakka/README.ja.md Kantoku/README.md Kantoku/README.ja.md"
for f in ${files}; do
  if [ ! -f "${f}" ]; then
    ng "${f} が無い"
  fi
done
[ "${fail}" -eq 0 ] || exit 1

# Gekidan: rustup を含む行に 1.89
for f in README.md README.ja.md; do
  if ! grep -F 'rustup' "${f}" | grep -qF '1.89'; then
    ng "${f} の rustup を含む行に 1.89 が無い"
  fi
done

# Daihon・Sakka: 1.89 がある
for f in Daihon/README.md Daihon/README.ja.md Sakka/README.md Sakka/README.ja.md; do
  if ! grep -qF '1.89' "${f}"; then
    ng "${f} に 1.89 が無い"
  fi
done

# Daihon: 1.85 が無い
for f in Daihon/README.md Daihon/README.ja.md; do
  if grep -qF '1.85' "${f}"; then
    ng "${f} に 1.85 が残っている: $(grep -nF '1.85' "${f}" | head -n 1)"
  fi
done

# Kantoku 英語
if ! grep -F 'Desktop app' Kantoku/README.md | grep -qF '1.90'; then
  ng "Kantoku/README.md の Desktop app を含む行に 1.90 が無い"
fi
if ! grep -F 'Headless CLI' Kantoku/README.md | grep -qF '1.89'; then
  ng "Kantoku/README.md の Headless CLI を含む行に 1.89 が無い"
fi

# Kantoku 日本語（箇条書きの行）
if ! grep -E '^[[:space:]]*[-*+][[:space:]]+(\*\*)?デスクトップアプリ' Kantoku/README.ja.md | grep -qF '1.90'; then
  ng "Kantoku/README.ja.md の「デスクトップアプリ」で始まる箇条書きの行に 1.90 が無い"
fi
if ! grep -E '^[[:space:]]*[-*+][[:space:]]+' Kantoku/README.ja.md | grep -F '画面なしの CLI' | grep -qF '1.89'; then
  ng "Kantoku/README.ja.md の「画面なしの CLI」を含む箇条書きの行に 1.89 が無い"
fi

exit "${fail}"
