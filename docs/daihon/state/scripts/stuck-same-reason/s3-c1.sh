#!/usr/bin/env bash
# daihon-check: stuck-same-reason/s3-c1
# def-hash: sha256:8477050e1a3eeb74dcd65a184219183455147aab3ac0397a3f8145e7abe3d648
# Kantoku の README（英語と日本語）の kantoku auto-fix の節に same_reason_stop と「同じ理由」/ same reason がある。英語の README のコードブロックの外にかなが無い
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

# 引数: ファイル 言語ごとの語 大文字小文字を問わないか(1/0)
# 出力: 1 行。ok / no_section / no_stop / no_phrase
section_check() {
  perl -CSDA -e '
    use strict; use warnings;
    my ($file, $phrase, $ci) = @ARGV;
    open(my $fh, "<:encoding(UTF-8)", $file) or die "open: $file";
    my @secs; my $cur = undef; my $fence = 0;
    while (my $line = <$fh>) {
      if ($line =~ /^\s*(```|~~~)/) { $fence = !$fence; }
      if (!$fence && $line =~ /^#{1,3}\s/) {
        push @secs, $cur if defined $cur;
        $cur = ($line =~ /^#{2,3}\s/) ? $line : undef;
        next;
      }
      $cur .= $line if defined $cur;
    }
    push @secs, $cur if defined $cur;
    my $best = "no_section";
    for my $s (@secs) {
      next unless index($s, "kantoku auto-fix") >= 0;
      $best = "no_stop" if $best eq "no_section";
      next unless index($s, "same_reason_stop") >= 0;
      $best = "no_phrase";
      my $hit = $ci ? (index(lc($s), lc($phrase)) >= 0) : (index($s, $phrase) >= 0);
      if ($hit) { print "ok\n"; exit 0; }
    }
    print $best, "\n";
  ' "$1" "$2" "$3"
}

fail=0

r="$(section_check "${en}" "same reason" 1)"
case "${r}" in
  ok) ;;
  no_section) echo "NG: ${en} に kantoku auto-fix を含む節が無い"; fail=1 ;;
  no_stop) echo "NG: ${en} の kantoku auto-fix を含む節に same_reason_stop が無い"; fail=1 ;;
  no_phrase) echo "NG: ${en} の kantoku auto-fix を含む節に same reason が無い"; fail=1 ;;
  *) echo "NG: ${en} を読めない（${r}）"; fail=1 ;;
esac

r="$(section_check "${ja}" "同じ理由" 0)"
case "${r}" in
  ok) ;;
  no_section) echo "NG: ${ja} に kantoku auto-fix を含む節が無い"; fail=1 ;;
  no_stop) echo "NG: ${ja} の kantoku auto-fix を含む節に same_reason_stop が無い"; fail=1 ;;
  no_phrase) echo "NG: ${ja} の kantoku auto-fix を含む節に「同じ理由」が無い"; fail=1 ;;
  *) echo "NG: ${ja} を読めない（${r}）"; fail=1 ;;
esac

# 英語の README のコードブロック（``` か ~~~ の囲み）の外のひらがな・カタカナ
kana="$(perl -CSD -ne '
  if (/^\s*(```|~~~)/) { $f = !$f; next; }
  print "$.\n" if !$f && /[\x{3041}-\x{3096}\x{309D}-\x{309F}\x{30A1}-\x{30FA}\x{30FC}-\x{30FF}]/;
' "${en}" | head -n 5 | tr '\n' ' ')"
if [ -n "${kana}" ]; then
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（行: ${kana}）"
  fail=1
fi

exit "${fail}"
