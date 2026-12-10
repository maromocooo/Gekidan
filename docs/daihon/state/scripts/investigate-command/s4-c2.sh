#!/usr/bin/env bash
# daihon-check: investigate-command/s4-c2
# def-hash: sha256:d5498aafd51f0b308d1c18e09d53635bc67a900620627f9baacbcb1dd354af83
# Kantoku の README（英語・日本語）の `kantoku investigate` の節に、呼び方・差し替え・確かめた版・未確認のことが書いてあるか確かめる。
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

# 見出し（## / ###。コードブロックの中は除く）の範囲ごとに、`kantoku investigate` を含み、
# 共通の語と言語ごとの語（どれか 1 つ）が全部ある範囲が 1 つでもあるか調べる。
cat > "${d}/section.pl" <<'PERL'
use strict; use warnings; use utf8;
my ($file, $lang) = @ARGV;
open(my $fh, '<:encoding(UTF-8)', $file) or die "cannot open $file\n";
my @lines = <$fh>; close $fh;
my @heads; my $fence = 0;
for my $i (0..$#lines) {
  my $l = $lines[$i];
  if ($l =~ /^\s{0,3}(```|~~~)/) { $fence = !$fence; next; }
  next if $fence;
  if ($l =~ /^(#{1,6}) /) { push @heads, [$i, length($1)]; }
}
my @common = ('--restricted', 'claude_command', 'claude_args', '2.1.340', 'Linux', 'CLAUDE.md');
my @any = $lang eq 'ja' ? ('確かめていない', '未確認') : ('not yet', 'unverified', 'untested');
my $best; my $found = 0; my $ok = 0;
for my $k (0..$#heads) {
  my ($start, $lv) = @{$heads[$k]};
  next unless $lv == 2 || $lv == 3;
  my $end = scalar(@lines);
  for my $m ($k+1..$#heads) { if ($heads[$m][1] <= $lv) { $end = $heads[$m][0]; last; } }
  my $text = join('', @lines[$start..$end-1]);
  next unless index($text, 'kantoku investigate') >= 0;
  $found = 1;
  my @miss = grep { index($text, $_) < 0 } @common;
  my $hit = 0;
  for my $w (@any) {
    if ($lang eq 'ja') { $hit = 1 if index($text, $w) >= 0; }
    else { $hit = 1 if index(lc($text), lc($w)) >= 0; }
  }
  push @miss, join(' / ', @any) unless $hit;
  if (!@miss) { $ok = 1; last; }
  $best = [@miss] if !defined($best) || @miss < @$best;
}
binmode(STDOUT, ':encoding(UTF-8)');
if ($ok) { print "OK\n"; exit 0; }
if (!$found) { print "NO_SECTION\n"; exit 1; }
print "MISSING ", join(', ', @$best), "\n"; exit 1;
PERL

# コードブロックの外のひらがな・カタカナを数える。
cat > "${d}/kana.pl" <<'PERL'
use strict; use warnings; use utf8;
my ($file) = @ARGV;
open(my $fh, '<:encoding(UTF-8)', $file) or die "cannot open $file\n";
binmode(STDOUT, ':encoding(UTF-8)');
my $fence = 0; my $n = 0; my $first = '';
while (my $l = <$fh>) {
  if ($l =~ /^\s{0,3}(```|~~~)/) { $fence = !$fence; next; }
  next if $fence;
  if ($l =~ /[\p{Hiragana}\p{Katakana}]/) { $n++; $first = "$.: $l" if $first eq ''; }
}
chomp $first;
print "$n\t$first\n";
PERL

fail=0
for pair in "en:${en}" "ja:${ja}"; do
  lang="${pair%%:*}"
  f="${pair#*:}"
  res="$(perl "${d}/section.pl" "${f}" "${lang}" 2>&1)"
  case "${res}" in
    OK) : ;;
    NO_SECTION)
      echo "NG: ${f} に kantoku investigate を含む節（## / ### の見出しの範囲）が無い"
      fail=1 ;;
    *)
      echo "NG: ${f} の kantoku investigate の節に足りない語がある: ${res#MISSING }"
      fail=1 ;;
  esac
done

kana="$(perl "${d}/kana.pl" "${en}" 2>&1)"
kn="${kana%%	*}"
if [ "${kn}" != "0" ]; then
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${kn} 行。最初: ${kana#*	}）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 両方の README の kantoku investigate の節に必要な語がそろい、英語の README のコードブロックの外にかなが無い"
exit 0
