#!/usr/bin/env bash
# daihon-check: decision-merged-by-hand/s3-c1
# def-hash: sha256:943c741ed91f977664cf213d62041235a9fd5b77f9802cd2445b044fa886e72f
# Kantoku の README（英語・日本語）の `kantoku auto-fix` の節に、手で dev に入れた判断待ちと、
# 仕分けてカードが消えた判断待ち（--release）のことが書いてあり、英語の README のコードブロックの外に
# ひらがな・カタカナが無いことを確かめる。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 節を取り出す: `## ` か `### ` の見出し（コードブロックの外）から次の見出しまで。
# `kantoku auto-fix` を含み、merged_by_hand・triaged・--release を全部含む節の行を出す。
# 足りないときは、`kantoku auto-fix` を含む節に無い語を標準エラーに出す。
cat > "${d}/sec.pl" <<'PERL'
use strict; use warnings;
my $file = shift;
open(my $fh, '<:encoding(UTF-8)', $file) or die "open: $!";
my @secs; my $cur; my $fence = 0;
while (my $l = <$fh>) {
  if ($l =~ /^\s*(```|~~~)/) { $fence = !$fence; }
  if (!$fence && $l =~ /^#{2,3} /) { $cur = []; push @secs, $cur; }
  push @$cur, $l if $cur;
}
my @need = ('merged_by_hand', 'triaged', '--release');
my $found = 0; my %seen_missing; my $any_af = 0;
binmode(STDOUT, ':encoding(UTF-8)');
for my $s (@secs) {
  my $t = join('', @$s);
  next unless index($t, 'kantoku auto-fix') >= 0;
  $any_af = 1;
  my @miss = grep { index($t, $_) < 0 } @need;
  if (@miss) { $seen_missing{$_}++ for @miss; next; }
  $found = 1;
  print $t;
}
if (!$found) {
  if (!$any_af) { print STDERR "kantoku auto-fix を含む節が無い\n"; }
  else { print STDERR "kantoku auto-fix を含む節に " . join('・', sort keys %seen_missing) . " が無い\n"; }
  exit 1;
}
exit 0;
PERL

# 節の中の行（箇条書き 1 つ = 1 行）で、意味の手がかりを確かめる。
cat > "${d}/sem.pl" <<'PERL'
use strict; use warnings; use utf8;
my ($lang, $file) = @ARGV;
open(my $fh, '<:encoding(UTF-8)', $file) or die "open: $!";
my @lines = <$fh>;
my ($hand, $rel) = (0, 0);
for my $l (@lines) {
  if ($lang eq 'ja') {
    $hand = 1 if $l =~ /手で/ && $l =~ /dev/ && $l =~ /判断待ち/ && $l =~ /外/;
    $rel  = 1 if $l =~ /仕分け/ && $l =~ /カード/ && $l =~ /判断待ち/ && $l =~ /--release/ && $l =~ /外/;
  } else {
    $hand = 1 if $l =~ /\b(by hand|manually|yourself|a person|by a person)\b/i && $l =~ /\bdev\b/ && $l =~ /decision/i
      && $l =~ /\b(clear|clears|cleared|drop|drops|dropped|remove|removes|removed|lift|lifts|lifted|dismiss|dismisses|dismissed|resolve|resolves|resolved|release|releases|released)\b/i;
    $rel  = 1 if $l =~ /triag/i && $l =~ /\bcard/i && $l =~ /decision/i && $l =~ /--release/;
  }
}
binmode(STDOUT, ':encoding(UTF-8)');
my @ng;
if ($lang eq 'ja') {
  push @ng, "日本語の節に、手で dev に入れた判断待ちをデーモンが外すことが書いていない" unless $hand;
  push @ng, "日本語の節に、仕分けてカードが消えた判断待ちを --release で外せることが書いていない" unless $rel;
} else {
  push @ng, "英語の節に、手で dev に入れた判断待ちをデーモンが外すこと（英語）が書いていない" unless $hand;
  push @ng, "英語の節に、仕分けてカードが消えた判断待ちを --release で外せること（英語）が書いていない" unless $rel;
}
print "$_\n" for @ng;
exit(@ng ? 1 : 0);
PERL

ng=0

if ! perl "${d}/sec.pl" "${ja}" > "${d}/ja.sec" 2> "${d}/ja.err"; then
  echo "NG: README.ja.md の $(head -n 1 "${d}/ja.err")"
  ng=1
elif ! perl "${d}/sem.pl" ja "${d}/ja.sec" > "${d}/ja.sem"; then
  while IFS= read -r line; do echo "NG: ${line}"; done < "${d}/ja.sem"
  ng=1
fi

if ! perl "${d}/sec.pl" "${en}" > "${d}/en.sec" 2> "${d}/en.err"; then
  echo "NG: README.md の $(head -n 1 "${d}/en.err")"
  ng=1
elif ! perl "${d}/sem.pl" en "${d}/en.sec" > "${d}/en.sem"; then
  while IFS= read -r line; do echo "NG: ${line}"; done < "${d}/en.sem"
  ng=1
fi

# README.md のコードブロックの外の行（行番号は元のファイルのまま）に、
# grep -nP '[\x{3040}-\x{30FF}]' と同じ当て方をする（macOS の grep は -P が無いので perl で当てる）。
perl -CSD -ne '
  if (/^\s*(```|~~~)/) { $f = !$f; next; }
  next if $f;
  print "$.:$_" if /[\x{3040}-\x{30FF}]/;
' "${en}" > "${d}/kana.txt"
if [ -s "${d}/kana.txt" ]; then
  n="$(wc -l < "${d}/kana.txt" | tr -d ' ')"
  first="$(head -n 1 "${d}/kana.txt" | cut -c1-120)"
  echo "NG: README.md のコードブロックの外にひらがな・カタカナの行が ${n} 行ある（最初: ${first}）"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: 両方の README の kantoku auto-fix の節に merged_by_hand・triaged・--release と説明があり、README.md のコードブロックの外にかなが無い"
exit 0
