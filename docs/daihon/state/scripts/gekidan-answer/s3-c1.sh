#!/usr/bin/env bash
# daihon-check: gekidan-answer/s3-c1
# def-hash: sha256:4f1d6ee0096e3c1ca4387273452ca119fc5a9853986e1b04fed82abf44fc95da
# README.md と README.ja.md の「gekidan status を含む ## 節」に gekidan answer の書き方があり、
# README.md のコードブロックの外にひらがな・カタカナが無いことを確かめる。

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

fail=0

for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  # `## ` 見出しで節に分け（コードブロックの中の行は見出しとみなさない）、
  # `gekidan status` を含む節のうち、すべての語を持つ節があるかを調べる。
  out="$(perl -CSD -e '
    my $file = shift;
    open(my $fh, "<:encoding(UTF-8)", $file) or die "open: $!";
    my @secs = (); my $cur = undef; my $fence = 0;
    while (my $l = <$fh>) {
      if ($l =~ /^\s*(```|~~~)/) { $fence = !$fence; }
      if (!$fence && $l =~ /^## /) { push @secs, $cur if defined $cur; $cur = ""; }
      $cur .= $l if defined $cur;
    }
    push @secs, $cur if defined $cur;
    my @need = ("gekidan answer", "--id", "--yes", "--text", "--by", "proxy", "answers");
    my @cand = grep { index($_, "gekidan status") >= 0 } @secs;
    if (!@cand) { print "NOSEC\n"; exit 0; }
    my $best = undef;
    for my $s (@cand) {
      my @miss = grep { index($s, $_) < 0 } @need;
      if (!defined $best || @miss < @$best) { $best = \@miss; }
    }
    print "MISS ", join(" ", @$best), "\n";
  ' "${f}")"
  case "${out}" in
    NOSEC)
      echo "NG: ${f} に gekidan status を含む ## 節が無い"
      fail=1
      ;;
    "MISS ")
      : ;;
    MISS*)
      miss="${out#MISS }"
      echo "NG: ${f} の gekidan status を含む節に無い語: ${miss}"
      fail=1
      ;;
    *)
      echo "NG: ${f} を読めない: ${out}"
      fail=1
      ;;
  esac
done

if [ -f README.md ]; then
  kana="$(perl -CSD -ne '
    BEGIN { $fence = 0; }
    if (/^\s*(```|~~~)/) { $fence = !$fence; next; }
    next if $fence;
    if (/[\p{Hiragana}\p{Katakana}]/) { print "$.: $_"; }
  ' README.md | head -n 3)"
  if [ -n "${kana}" ]; then
    first="$(printf '%s\n' "${kana}" | head -n 1 | cut -c1-120)"
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある（行 ${first}）"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "README.md と README.ja.md の gekidan status の節に gekidan answer の書き方がある"
exit 0
