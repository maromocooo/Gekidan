#!/usr/bin/env bash
# daihon-check: script-ng-line/s2-c1
# def-hash: sha256:f72c591bb4a23eaa6282e8c54803b250e132ec6e514a2f30f5c456ca17227cab
# README（日本語・英語）に NG: の決まりが書いてあるかを確かめる。
set -u

command -v perl >/dev/null 2>&1 || { echo "perl が無いので確かめられない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

for f in Kantoku/README.ja.md Kantoku/README.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

grep -n 'NG:' Kantoku/README.ja.md Kantoku/README.md > "${d}/out.txt"
cat "${d}/out.txt"

LC_ALL=C perl -CSD -Mutf8 -e '
  use strict; use warnings;
  open(my $fh, "<:encoding(UTF-8)", $ARGV[0]) or die "NG: 出力を読めない\n";
  my ($ja_n, $en_n, $ja_ok, $en_ok) = (0, 0, 0, 0);
  while (my $l = <$fh>) {
    chomp $l;
    if ($l =~ s/^Kantoku\/README\.ja\.md://) {
      $ja_n++;
      $ja_ok = 1 if index($l, "原因") >= 0 && index($l, "で始まる") >= 0 && index($l, "落ち") >= 0;
    } elsif ($l =~ s/^Kantoku\/README\.md://) {
      $en_n++;
      $en_ok = 1 if index($l, "cause") >= 0 && index($l, "starting with") >= 0
                 && index($l, "fail") >= 0 && $l !~ /[\p{Hiragana}\p{Katakana}]/;
    }
  }
  my $rc = 0;
  if ($ja_n < 1) { print "NG: README.ja.md に NG: を含む行が無い\n"; $rc = 1; }
  if ($en_n < 1) { print "NG: README.md に NG: を含む行が無い\n"; $rc = 1; }
  if ($ja_n >= 1 && !$ja_ok) { print "NG: README.ja.md の NG: の行に、原因・で始まる・落ち をすべて含む行が無い\n"; $rc = 1; }
  if ($en_n >= 1 && !$en_ok) { print "NG: README.md の NG: の行に、cause・starting with・fail をすべて含み、ひらがな・カタカナの無い行が無い\n"; $rc = 1; }
  exit $rc;
' "${d}/out.txt"
rc=$?
if [ "${rc}" -eq 0 ]; then
  echo "OK: 両方の README に NG: の決まりが書いてある"
fi
exit "${rc}"
