#!/usr/bin/env bash
# daihon-check: investigate-command/s4-c1
# def-hash: sha256:73acfa14efd34ff1b3368d8025c44d42725ddab45d9a8b4d852cb585e9531751
# Kantoku/README.md と Kantoku/README.ja.md の `kantoku investigate` の節を確かめる。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 節を切り出す perl: コードブロックの外の `## ` / `### ` の見出しで区切り、
# `kantoku investigate` を含む節のうち、必要な文字列がいちばん多くそろう節について、
# 欠けた文字列を 1 行ずつ出す（全部そろえば何も出さない）。
# 引数: ファイル, 大文字小文字を問わない文字列の数(先頭から), 文字列...
cat > "${d}/section.pl" <<'PERL'
use strict;
use warnings;
use utf8;
binmode(STDOUT, ':encoding(UTF-8)');
my ($file, $ci_count, @needles) = map { utf8::decode($_); $_ } @ARGV;
open(my $fh, '<:encoding(UTF-8)', $file) or die "cannot open $file\n";
my @sections;
my $cur = '';
my $in_code = 0;
while (my $line = <$fh>) {
  if ($line =~ /^\s*(```|~~~)/) {
    $in_code = !$in_code;
    $cur .= $line;
    next;
  }
  if (!$in_code && $line =~ /^#{2,3} /) {
    push @sections, $cur;
    $cur = $line;
    next;
  }
  $cur .= $line;
}
push @sections, $cur;
close($fh);
my @cands = grep { index($_, 'kantoku investigate') >= 0 } @sections;
if (!@cands) {
  print "NO_SECTION\n";
  exit 0;
}
my $best;
for my $s (@cands) {
  my @miss;
  for my $i (0 .. $#needles) {
    my $n = $needles[$i];
    my $ok = $i < $ci_count ? (index(lc($s), lc($n)) >= 0) : (index($s, $n) >= 0);
    push @miss, $n unless $ok;
  }
  if (!defined($best) || @miss < @$best) { $best = \@miss; }
}
print "$_\n" for @$best;
PERL

common=("investigate.json" "tool_sources" "timeout" "per_day" "investigator" ".kantoku/investigations/" "KANTOKU_INVESTIGATOR")
fail=0

out_en="$(perl "${d}/section.pl" "${en}" 1 "read-only" "${common[@]}")" || { echo "NG: ${en} を読めない"; exit 1; }
if [ "${out_en}" = "NO_SECTION" ]; then
  echo "NG: ${en} に kantoku investigate を含む節が無い"
  fail=1
elif [ -n "${out_en}" ]; then
  echo "NG: ${en} の kantoku investigate の節に無いもの: $(printf '%s ' ${out_en})"
  fail=1
fi

out_ja="$(perl "${d}/section.pl" "${ja}" 0 "道具の側" "台本の側" "製品の側" "環境" "読むだけ" "${common[@]}")" || { echo "NG: ${ja} を読めない"; exit 1; }
if [ "${out_ja}" = "NO_SECTION" ]; then
  echo "NG: ${ja} に kantoku investigate を含む節が無い"
  fail=1
elif [ -n "${out_ja}" ]; then
  echo "NG: ${ja} の kantoku investigate の節に無いもの: $(printf '%s ' ${out_ja})"
  fail=1
fi

# 英語の README のコードブロックの外にひらがな・カタカナが無いこと
kana="$(perl -CSD -ne 'BEGIN { $c = 0 } if (/^\s*(```|~~~)/) { $c = !$c; next } if (!$c && /[\x{3041}-\x{309F}\x{30A0}-\x{30FF}]/) { chomp; print "$.: $_\n" }' "${en}")"
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 英語と日本語の README の kantoku investigate の節に必要な語がそろい、英語の README のコードブロックの外にかなが無い"
exit 0
