#!/usr/bin/env bash
# daihon-check: daemon-investigate/s3-c1
# def-hash: sha256:d092c0ea709493f817bcb8c6dd2ceb5519327ba753dcf9097369c29a46823223
# Kantoku の README（英語・日本語）の `kantoku auto-fix` の節に、調べ役の説明があるか確かめる。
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

# 節（## か ### の見出しから、次の ## か ### の見出しの手前まで。コードブロックの中の行は見出しに数えない）のうち、
# `kantoku auto-fix` を含むものについて、要る語がすべてある節が 1 つでもあるかを調べる。
# 引数: ファイル 言語(en|ja)。足りないときは、いちばん多く揃った節で足りない語を 1 行出して 1 で終わる。
check_section() {
  perl -CSD -Mutf8 -e '
    use strict; use warnings;
    my ($file, $lang) = @ARGV;
    open(my $fh, "<:encoding(UTF-8)", $file) or do { print "NG: $file を読めない\n"; exit 1; };
    my @secs; my $cur = undef; my $fence = 0;
    while (my $l = <$fh>) {
      if ($l =~ /^\s*(```|~~~)/) { $fence = !$fence; }
      if (!$fence && $l =~ /^(##|###) /) { push @secs, $cur if defined $cur; $cur = ""; }
      $cur .= $l if defined $cur;
    }
    push @secs, $cur if defined $cur;
    my @need = ("investigate.json", "first_failure", "stop", ".kantoku/investigations");
    my $best_missing = undef; my $found_any = 0;
    for my $s (@secs) {
      next unless index($s, "kantoku auto-fix") >= 0;
      $found_any = 1;
      my @miss = grep { index($s, $_) < 0 } @need;
      if ($lang eq "ja") { push @miss, "調べ役" if index($s, "調べ役") < 0; }
      else { push @miss, "investigat で始まる語" unless $s =~ /(?<![A-Za-z])investigat/i; }
      if (!@miss) { exit 0; }
      $best_missing = [@miss] if !defined $best_missing || @miss < @$best_missing;
    }
    if (!$found_any) { print "NG: $file に `kantoku auto-fix` を含む節が無い\n"; exit 1; }
    print "NG: $file の `kantoku auto-fix` を含む節に " . join("・", @$best_missing) . " が無い\n";
    exit 1;
  ' "$1" "$2"
}

rc=0
check_section "${en}" en || rc=1
check_section "${ja}" ja || rc=1

# 英語の README のコードブロック（``` か ~~~ で囲んだ範囲）の外に、ひらがなとカタカナが無いこと。
perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($file) = @ARGV;
  open(my $fh, "<:encoding(UTF-8)", $file) or do { print "NG: $file を読めない\n"; exit 1; };
  my $fence = 0; my $bad = 0;
  while (my $l = <$fh>) {
    if ($l =~ /^\s*(```|~~~)/) { $fence = !$fence; next; }
    next if $fence;
    if ($l =~ /[\p{Hiragana}\p{Katakana}]/) {
      if (!$bad) { print "NG: $file のコードブロックの外にひらがなかカタカナがある（$. 行め）\n"; }
      $bad = 1;
    }
  }
  exit($bad ? 1 : 0);
' "${en}" || rc=1

exit "${rc}"
