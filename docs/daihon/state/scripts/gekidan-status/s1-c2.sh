#!/usr/bin/env bash
# daihon-check: gekidan-status/s1-c2
# def-hash: sha256:a15e354e39ee9574a69a47f88bd3b88835a0b60aa8451358e8f5f55c23a8183c
# ルートに Cargo.toml が無いこと、Sakka が --locked --offline で metadata を出せること、
# 2 つの README の build-tools.sh を含む最初のコードブロックが 0d73000 と同じことを確かめる。

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからない"
  exit 77
fi
if ! git cat-file -e "0d73000^{commit}" 2>/dev/null; then
  echo "commit 0d73000 が手元に無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

test -e Cargo.toml; root=$?
echo "root=${root}"
if [ "${root}" != "1" ]; then
  echo "NG: root=${root}（ルートに Cargo.toml がある）"
  fail=1
fi

( cd Sakka && cargo metadata --locked --offline --format-version 1 > /dev/null ); sakka=$?
echo "sakka=${sakka}"
if [ "${sakka}" != "0" ]; then
  echo "NG: sakka=${sakka}（Sakka で cargo metadata --locked --offline が通らない）"
  fail=1
fi

# build-tools.sh を含む最初のコードブロックの中身を取り出す
extract() {
  awk '
    /^[ \t]*```/ {
      if (inb) {
        inb = 0
        if (blk ~ /scripts\/build-tools\.sh/) { printf "%s", blk; found = 1; exit }
      } else { inb = 1; blk = "" }
      next
    }
    inb { blk = blk $0 "\n" }
    END { if (!found) exit 3 }
  ' "$1"
}

for f in README.md README.ja.md; do
  if ! git show "0d73000:${f}" > "${d}/old-${f}" 2>/dev/null; then
    echo "NG: 0d73000 の ${f} が読めない"
    fail=1
    continue
  fi
  if [ ! -f "${f}" ]; then
    echo "NG: 今の ${f} が無い"
    fail=1
    continue
  fi
  if ! extract "${d}/old-${f}" > "${d}/old-block-${f}"; then
    echo "NG: 0d73000 の ${f} に scripts/build-tools.sh を含むコードブロックが無い"
    fail=1
    continue
  fi
  if ! extract "${f}" > "${d}/new-block-${f}"; then
    echo "NG: 今の ${f} に scripts/build-tools.sh を含むコードブロックが無い"
    fail=1
    continue
  fi
  if cmp -s "${d}/old-block-${f}" "${d}/new-block-${f}"; then
    echo "${f}: コードブロックは 0d73000 と同じ"
  else
    diff "${d}/old-block-${f}" "${d}/new-block-${f}"
    echo "NG: ${f} の scripts/build-tools.sh を含む最初のコードブロックが 0d73000 と違う"
    fail=1
  fi
done

exit "${fail}"
