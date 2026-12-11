#!/usr/bin/env bash
# daihon-check: brief-changed-ids/s2-c1
# def-hash: sha256:4824e9ffb3b0eac93a869fd59811a4bec2a3a6244441241bb01fb4d7fb382083
# Sakka の README（英語・日本語）の `sakka brief` を見出しに含む ### 節に
# "changed_ids" と added・changed・declined・removed があり、
# 英語の README のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

for f in Sakka/README.md Sakka/README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  out="${d}/section.txt"
  # コードブロックの中の行は見出しとして扱わない。
  # `### ` 見出しで `sakka brief` を含むものから、次の ### 以上の見出しの手前まで。
  perl -CSD -ne '
    if (/^\s*(```|~~~)/) { $fence = !$fence; print if $in; next; }
    if (!$fence && /^(#{1,3}) /) {
      if (/^### / && /sakka brief/) { $in = 1; print; next; }
      $in = 0;
    }
    print if $in;
  ' "${f}" > "${out}"
  if [ ! -s "${out}" ]; then
    echo "NG: ${f} に sakka brief を見出しに含む ### 節が無い"
    fail=1
    continue
  fi
  if ! grep -q '"changed_ids"' "${out}"; then
    echo "NG: ${f} の sakka brief の節に \"changed_ids\" が無い"
    fail=1
  fi
  for k in added changed declined removed; do
    if ! perl -CSD -ne 'BEGIN { $k = shift @ARGV } $hit = 1 if /\b\Q$k\E\b/; END { exit($hit ? 0 : 1) }' "${k}" "${out}"; then
      echo "NG: ${f} の sakka brief の節に ${k} が無い"
      fail=1
    fi
  done
done

if [ -f Sakka/README.md ]; then
  kana="${d}/kana.txt"
  perl -CSD -ne '
    if (/^\s*(```|~~~)/) { $fence = !$fence; next; }
    print "$.: $_" if !$fence && /[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/;
  ' Sakka/README.md > "${kana}"
  if [ -s "${kana}" ]; then
    first="$(head -n 1 "${kana}")"
    echo "NG: Sakka/README.md のコードブロックの外にひらがなかカタカナがある（${first}）"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 英語・日本語の README の sakka brief の節に \"changed_ids\" と 4 つのキーがあり、英語の README のコードブロックの外にかなが無い"
exit 0
