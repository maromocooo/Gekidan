#!/usr/bin/env bash
# daihon-check: browser-view/s1-c5
# def-hash: sha256:e8979306077b871973312a5c61b383d3a551f5fbdd88e35494763c20cb61b923
# ページの雛形（<!doctype html>）を持つファイルが daihon-core の src の下にだけあり、Daihon/src の下には無いことを確かめる。

for dir in Daihon/src Daihon/crates/daihon-core/src; do
  if [ ! -d "${dir}" ]; then
    echo "NG: ${dir} が見つからない"
    exit 1
  fi
done

out="$(grep -rlE '<!(doctype|DOCTYPE) html' Daihon/src Daihon/crates/daihon-core/src)"
code=$?
if [ "${code}" -gt 1 ]; then
  echo "NG: grep が失敗した（終了コード ${code}）"
  exit 1
fi

in_cli="$(printf '%s\n' "${out}" | grep -E '^Daihon/src/' || true)"
in_core="$(printf '%s\n' "${out}" | grep -E '^Daihon/crates/daihon-core/src/' || true)"

if [ -n "${in_cli}" ]; then
  echo "NG: Daihon/src の下にページの雛形を持つファイルがある: $(printf '%s' "${in_cli}" | tr '\n' ' ')"
  exit 1
fi
if [ -z "${in_core}" ]; then
  echo "NG: crates/daihon-core/src の下にページの雛形を持つファイルが無い"
  exit 1
fi

echo "OK: ページの雛形は daihon-core にだけある: $(printf '%s' "${in_core}" | tr '\n' ' ')"
exit 0
