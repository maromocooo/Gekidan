#!/usr/bin/env bash
# daihon-check: persona-keep-approved/s3-c1
# def-hash: sha256:6cdd21310a75a86211dcf750ba3a09fe60472e0a3d72785f228239e933599831
# Sakka/README.md と Sakka/README.ja.md の両方に approved_personas_changed があり、
# Sakka/README.md のコードブロック（``` や ~~~ の囲み）の外にひらがなとカタカナが無いことを確かめる。
set -u

en="Sakka/README.md"
ja="Sakka/README.ja.md"
fail=0

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

for f in "${en}" "${ja}"; do
  if ! grep -q 'approved_personas_changed' "${f}"; then
    echo "NG: ${f} に approved_personas_changed が無い"
    fail=1
  fi
done

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

# コードブロックの外の行のうち、ひらがな・カタカナ（半角カタカナ・小書きの拡張を含む）を含む行を出す
kana="$(perl -CSD -ne '
  if (defined $fc) {
    if (/^ {0,3}(\Q$fc\E{$fl,})\s*$/) { undef $fc; }
    next;
  }
  if (/^ {0,3}(`{3,}|~{3,})/) {
    my $m = $1; $fc = substr($m, 0, 1); $fl = length($m);
    next;
  }
  print "$.: $_" if /[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/;
' "${en}")"
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 両方の README に approved_personas_changed があり、英語の README のコードブロックの外にひらがな・カタカナは無い"
exit 0
