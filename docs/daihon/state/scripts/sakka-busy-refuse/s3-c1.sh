#!/usr/bin/env bash
# daihon-check: sakka-busy-refuse/s3-c1
# def-hash: sha256:12ebd916ce23cb5eecfe6b94b5d035e389633b69eb65c7d44fe9e4f0a5e737b1
# Sakka の README（英語と日本語）に、auto-fix-running.json と 75 を両方含む段落があること、
# 英語の README のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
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
done

# 空行（空白だけの行を含む）で区切られたまとまりのうち、両方を含むものの数を数える
count_para() {
  perl -e '
    local $/; my $t = <STDIN>;
    my @p = split /\n[ \t]*\n/, $t;
    my $n = 0;
    for (@p) { $n++ if index($_, "auto-fix-running.json") >= 0 && index($_, "75") >= 0; }
    print $n;
  ' < "$1"
}

for f in "${en}" "${ja}"; do
  n="$(count_para "${f}")"
  if [ "${n:-0}" -lt 1 ]; then
    echo "NG: ${f} に auto-fix-running.json と 75 をどちらも含む段落が無い"
    fail=1
  fi
done

# 英語の README の、フェンス（``` か ~~~）で囲まれたコードブロックの外にあるひらがな・カタカナ
kana="$(perl -CSD -ne '
  if (/^\s*(```|~~~)/) { $in = !$in; next; }
  next if $in;
  print "$.: $_" if /[\x{3041}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/;
' < "${en}")"
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 両方の README に auto-fix-running.json と 75 を含む段落があり、英語の README のコードブロック外にかなが無い"
exit 0
