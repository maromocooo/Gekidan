#!/usr/bin/env bash
# daihon-check: browser-view/s1-c5
# def-hash: sha256:11a1eec71e1594dcbcfc01851f961ddc276d6107bc4e297a0a4512bd482fab8f
# 期待: ページの雛形（<!doctype html）を持つファイルが Daihon/crates/daihon-core/src の下にだけあり、
#       Daihon/src の下には無い。
set -u

core_dir="Daihon/crates/daihon-core/src"
cli_dir="Daihon/src"

if [ ! -d "$core_dir" ] || [ ! -d "$cli_dir" ]; then
  echo "Daihon/src か Daihon/crates/daihon-core/src が見つからない" >&2
  exit 77
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/s1-c5.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

grep -rlE '<!(doctype|DOCTYPE) html' "$cli_dir" "$core_dir" > "$tmp/hits.txt" 2>/dev/null
cat "$tmp/hits.txt"

fail=0

if grep -q "^$core_dir/" "$tmp/hits.txt"; then
  :
else
  echo "NG: $core_dir の下にページの雛形を持つファイルが無い" >&2
  fail=1
fi

if grep -q "^$cli_dir/" "$tmp/hits.txt"; then
  echo "NG: $cli_dir の下にページの雛形を持つファイルがある:" >&2
  grep "^$cli_dir/" "$tmp/hits.txt" >&2
  fail=1
fi

[ "$fail" -eq 0 ] && echo "OK: ページの雛形は daihon-core の下にだけある"
exit "$fail"
