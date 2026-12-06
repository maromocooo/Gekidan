#!/usr/bin/env bash
# daihon-check: daemon-fix-rebuild/s4-c1
# def-hash: sha256:34d54b7f37cce76db9920a4ee55040b38b703ba1687bca36094150052c98ca8b
# Kantoku の README（英語・日本語）に .kantoku-guard.json の rebuild の段落があり、
# 英語の README のコードブロックの外にひらがな・カタカナが無いことを確かめる。

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi
for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

fail=0

# 段落（空行で区切られたまとまり）のうち、.kantoku-guard.json と rebuild をどちらも含み、
# さらに指定の 2 語を含むものがあるか。
# 引数: ファイル 語1 語2。終了コード 0 = ある、2 = guard と rebuild の段落はあるが語が足りない、1 = 段落が無い
check_para() {
  perl -CSD -Mutf8 -e '
    use strict;
    my ($file, $w1, $w2) = @ARGV;
    utf8::decode($w1); utf8::decode($w2);
    open(my $fh, "<:encoding(UTF-8)", $file) or exit 3;
    local $/; my $t = <$fh>; close $fh;
    my @paras = split /\n[ \t]*\n/, $t;
    my $found = 0;
    for my $p (@paras) {
      next unless index($p, ".kantoku-guard.json") >= 0 && index($p, "rebuild") >= 0;
      $found = 1;
      exit 0 if index($p, $w1) >= 0 && index($p, $w2) >= 0;
    }
    exit($found ? 2 : 1);
  ' "$@"
}

check_para "${en}" "rebuild" "guard"
rc=$?
if [ "${rc}" -eq 1 ]; then
  echo "NG: ${en} に .kantoku-guard.json と rebuild をどちらも含む段落が無い"; fail=1
elif [ "${rc}" -ne 0 ]; then
  echo "NG: ${en} の .kantoku-guard.json と rebuild の段落に rebuild と guard がそろっていない"; fail=1
fi

check_para "${ja}" "作り直" "守る"
rc=$?
if [ "${rc}" -eq 1 ]; then
  echo "NG: ${ja} に .kantoku-guard.json と rebuild をどちらも含む段落が無い"; fail=1
elif [ "${rc}" -ne 0 ]; then
  echo "NG: ${ja} の .kantoku-guard.json と rebuild の段落に 作り直 と 守る がそろっていない"; fail=1
fi

# 英語の README のコードブロック（``` または ~~~ の囲み）の外のひらがな・カタカナ
kana="$(perl -CSD -ne '
  if (/^\s*(```|~~~)/) { $in = !$in; next; }
  next if $in;
  if (/[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) { print "$.: $_"; }
' "${en}")"
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1 | cut -c1-120)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

exit "${fail}"
