#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s3-c3
# def-hash: sha256:5a347d3d55d9b412f9da20f2839f47ac8abf2d3284c274a08d3f314663c4550e
# README（Kantoku の英語・日本語、Gekidan の英語）に、
# 「デスクトップのアプリは macOS のみ、見張りと CLI は Linux でも動く」が一文（1 行）で書いてあるかを読む。
set -u
export LC_ALL=C

fail=0

# 英語: 1 行の中に desktop app / macOS only / watcher / CLI（または command-line）/ Linux がそろう行があるか
check_en() {
  f="$1"
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    return
  fi
  hit="$(grep -i 'desktop app' "${f}" \
    | grep -i 'macOS only' \
    | grep -i 'watcher' \
    | grep -i -E 'CLI|command-line' \
    | grep -i 'Linux' || true)"
  if [ -z "${hit}" ]; then
    echo "NG: ${f} に、desktop app が macOS only で watcher と CLI が Linux でも動くことを書いた一文が無い"
    fail=1
  fi
}

# 日本語: 1 行の中に デスクトップのアプリ / macOS のみ / 見張り / CLI / Linux でも動 がそろう行があるか
check_ja() {
  f="$1"
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    return
  fi
  hit="$(grep -F 'デスクトップのアプリ' "${f}" \
    | grep -F 'macOS のみ' \
    | grep -F '見張り' \
    | grep -F 'CLI' \
    | grep -F 'Linux でも動' || true)"
  if [ -z "${hit}" ]; then
    echo "NG: ${f} に、デスクトップのアプリは macOS のみで見張りと CLI は Linux でも動くことを書いた一文が無い"
    fail=1
  fi
}

check_en "Kantoku/README.md"
check_ja "Kantoku/README.ja.md"
check_en "README.md"

exit "${fail}"
