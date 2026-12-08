#!/usr/bin/env bash
# daihon-check: new-spike-commit/s3-c2
# def-hash: sha256:3251c5144c426b63b9733de482749bbd16b844cd1443917e25ec9fe6c4b7d38c
# README の Quick start の最初のコードブロック（scripts/build-tools.sh を含むもの）が f3ab30a から変わらず、
# README.md のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi
if ! git cat-file -e f3ab30a^{commit} 2>/dev/null; then
  echo "commit f3ab30a が無いので確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 1 つ目の引数のファイルから、scripts/build-tools.sh を含む最初のコードブロックの中身を出す
cat > "${d}/block.pl" <<'PL'
use strict; use warnings;
my ($in, @buf, $found) = (0);
open(my $fh, '<', $ARGV[0]) or die "open: $!";
while (my $l = <$fh>) {
  if ($l =~ /^```/) {
    if ($in) {
      my $body = join('', @buf);
      if ($body =~ m{scripts/build-tools\.sh}) { print $body; $found = 1; last; }
      @buf = (); $in = 0;
    } else { $in = 1; }
    next;
  }
  push @buf, $l if $in;
}
exit($found ? 0 : 3);
PL

# コードブロックの外のひらがな・カタカナを出す
cat > "${d}/kana.pl" <<'PL'
use strict; use warnings;
binmode(STDOUT, ':encoding(UTF-8)');
my $in = 0; my $n = 0;
open(my $fh, '<:encoding(UTF-8)', $ARGV[0]) or die "open: $!";
while (my $l = <$fh>) {
  if ($l =~ /^```/) { $in = !$in; next; }
  next if $in;
  if ($l =~ /[\x{3040}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) {
    print "line $.: $l"; $n++;
  }
}
exit($n ? 1 : 0);
PL

fail=0
for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: 今の ${f} が無い"
    fail=1; continue
  fi
  if ! git show "f3ab30a:${f}" > "${d}/old-${f}" 2>/dev/null; then
    echo "NG: f3ab30a に ${f} が無い"
    fail=1; continue
  fi
  if ! perl "${d}/block.pl" "${d}/old-${f}" > "${d}/old-block-${f}"; then
    echo "NG: f3ab30a の ${f} に scripts/build-tools.sh を含むコードブロックが無い"
    fail=1; continue
  fi
  if ! perl "${d}/block.pl" "${f}" > "${d}/new-block-${f}"; then
    echo "NG: 今の ${f} に scripts/build-tools.sh を含むコードブロックが無い"
    fail=1; continue
  fi
  if ! cmp -s "${d}/old-block-${f}" "${d}/new-block-${f}"; then
    echo "NG: ${f} の scripts/build-tools.sh を含む最初のコードブロックの中身が f3ab30a と違う"
    diff "${d}/old-block-${f}" "${d}/new-block-${f}" | head -n 20
    fail=1
  fi
done

if [ -f README.md ]; then
  perl "${d}/kana.pl" README.md > "${d}/kana.txt"
  rc=$?
  if [ "${rc}" -eq 1 ]; then
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある（$(head -n 1 "${d}/kana.txt" | tr -d '\n')）"
    head -n 10 "${d}/kana.txt"
    fail=1
  elif [ "${rc}" -ne 0 ]; then
    echo "NG: README.md を読めない"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 2 つの README の build-tools.sh を含むコードブロックは f3ab30a と同じ。README.md のコードブロックの外にかなは無い"
exit 0
