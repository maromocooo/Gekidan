#!/usr/bin/env bash
# daihon-check: fix-git-moves/s2-c1
# def-hash: sha256:f47fd748c914b288cbcc9adb0644c42d139ae3ad815751e3459f73c9c9816260
# README（日本語と英語）に git_moves が書かれ、stash と HEAD があり、英語の行にかなが無いことを確かめる
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "SKIP: perl がない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

grep -n 'git_moves' Kantoku/README.ja.md Kantoku/README.md > "${d}/out.txt" 2> "${d}/err.txt"
code=$?
cat "${d}/out.txt"
if [ "${code}" -ge 2 ]; then
  echo "NG: grep が失敗した（終了コード ${code}）"
  cat "${d}/err.txt"
  exit 1
fi

grep '^Kantoku/README\.ja\.md:' "${d}/out.txt" > "${d}/ja.txt" || true
grep '^Kantoku/README\.md:' "${d}/out.txt" > "${d}/en.txt" || true

if [ ! -s "${d}/ja.txt" ]; then
  echo "NG: Kantoku/README.ja.md に git_moves の行がない"
  exit 1
fi
if [ ! -s "${d}/en.txt" ]; then
  echo "NG: Kantoku/README.md に git_moves の行がない"
  exit 1
fi

if ! grep 'stash' "${d}/ja.txt" | grep -q 'HEAD'; then
  echo "NG: README.ja.md の行に stash と HEAD をどちらも含む行がない"
  exit 1
fi
if ! grep 'stash' "${d}/en.txt" | grep -q 'HEAD'; then
  echo "NG: README.md の行に stash と HEAD をどちらも含む行がない"
  exit 1
fi

# ひらがな（U+3040-309F）・カタカナ（U+30A0-30FF, U+31F0-31FF, 半角 U+FF66-FF9F）
if perl -CSD -ne 'if (/[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) { $f = 1 } END { exit($f ? 0 : 1) }' "${d}/en.txt"; then
  echo "NG: README.md の git_moves の行にひらがなかカタカナがある"
  exit 1
fi

echo "OK: 両方の README に git_moves の行があり、stash と HEAD を含み、英語の行にかなが無い"
exit 0
