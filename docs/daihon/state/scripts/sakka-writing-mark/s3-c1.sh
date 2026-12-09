#!/usr/bin/env bash
# daihon-check: sakka-writing-mark/s3-c1
# def-hash: sha256:5639d70da4b177903bb97948c1ecab1b0637bae771ac0ecebd42f3778492605a
# Sakka の README（英語と日本語）に印のファイルの段落があり、英語の README のコードブロックの外にかなが無いことを確かめる
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

en="Sakka/README.md"
ja="Sakka/README.ja.md"
fail=0

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
  # 空行で区切られた段落のうち、3 つの語をどれも含むものの数
  n="$(perl -CSD -e '
    local $/; my $t = <STDIN>; my $c = 0;
    for my $p (split /\n[ \t]*\n/, $t) {
      $c++ if index($p, "sakka-writing.json") >= 0 && index($p, "pid") >= 0 && index($p, "started_at") >= 0;
    }
    print $c;
  ' < "${f}")"
  if [ "${n:-0}" -lt 1 ]; then
    echo "NG: ${f} に sakka-writing.json と pid と started_at をどれも含む段落が無い"
    fail=1
  fi
done

# 英語の README の、フェンスのコードブロックの外にあるひらがな・カタカナ
kana="$(perl -CSD -ne '
  if (/^\s*(```|~~~)/) { $in = !$in; next; }
  next if $in;
  print "$.: $_" if /[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/;
' < "${en}")"
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
