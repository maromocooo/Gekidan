#!/usr/bin/env bash
# daihon-check: version-set-pin/s4-c1
# def-hash: sha256:53a58833dd481e8dc0d85947c397c35749b3532d7b74971e7093ddd9f4e7cd3b
# README（英語・日本語）の 4 つのどれにも、daihon-core と rev と Cargo.lock を
# すべて含む段落（空行で区切られたまとまり）があることを確かめる。
set -u

status=0
for f in Kantoku/README.md Kantoku/README.ja.md Sakka/README.md Sakka/README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    status=1
    continue
  fi
  n="$(awk 'BEGIN { RS = ""; c = 0 }
    index($0, "daihon-core") > 0 && index($0, "rev") > 0 && index($0, "Cargo.lock") > 0 { c++ }
    END { print c }' "${f}")"
  if [ "${n:-0}" -eq 0 ]; then
    echo "NG: ${f} に daihon-core と rev と Cargo.lock をすべて含む段落が無い"
    status=1
  else
    echo "ok: ${f}（該当する段落 ${n} 個）"
  fi
done
exit "${status}"
