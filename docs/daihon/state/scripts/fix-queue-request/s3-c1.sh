#!/usr/bin/env bash
# daihon-check: fix-queue-request/s3-c1
# def-hash: sha256:6d24a25f4d605ddabdf4e453331c132a61070c036d10bc6c9831a9c03c5344e6
# Kantoku の README（英語・日本語）に --enqueue・--dequeue と、
# --enqueue を含む段落の DAIHON_AGENT があり、英語の README のコードブロックの外に
# ひらがな・カタカナが無いことを確かめる。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
fail=0

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
  if ! grep -q -e '--enqueue' "${f}"; then
    echo "NG: ${f} に --enqueue が無い"
    fail=1
  fi
  if ! grep -q -e '--dequeue' "${f}"; then
    echo "NG: ${f} に --dequeue が無い"
    fail=1
  fi
  # 空行で区切られたまとまり（段落）ごとに見て、--enqueue と DAIHON_AGENT を両方含む段落があるか
  n=$(awk 'BEGIN { RS = "" } index($0, "--enqueue") > 0 && index($0, "DAIHON_AGENT") > 0 { c++ } END { print c + 0 }' "${f}")
  if [ "${n}" -eq 0 ]; then
    echo "NG: ${f} の --enqueue を含む段落に DAIHON_AGENT が無い"
    fail=1
  fi
done

# 英語の README のコードブロック（``` か ~~~ で囲んだ所）の外のひらがな・カタカナ
kana=$(perl -CSD -ne 'if (/^\s*(```|~~~)/) { $f = !$f; next } print "$.: $_" if !$f && /[\x{3040}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/' "${en}")
if [ -n "${kana}" ]; then
  first=$(printf '%s\n' "${kana}" | head -n 1 | cut -c 1-120)
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: README の --enqueue・--dequeue・DAIHON_AGENT と、英語の README のかなを確かめた"
exit 0
