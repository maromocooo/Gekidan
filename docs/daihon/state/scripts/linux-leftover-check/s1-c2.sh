#!/usr/bin/env bash
# daihon-check: linux-leftover-check/s1-c2
# def-hash: sha256:9d27cc4ad01e83cb1db224fa912a60fa3195da707df6594a6d3a9c3d61c42e85
# process.rs の #[cfg(test)] より前に "-0" が無く、let leftovers の行で
# 残りを見るために呼ぶ関数の本体に Command::new が無いことを確かめる。
set -u

f="Kantoku/crates/kantoku-core/src/process.rs"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# #[cfg(test)] の行より前の部分
perl -ne 'last if /^\s*#\[cfg\(test\)\]\s*$/; print' "${f}" > "${d}/head.rs"

rc=0
if grep -qF '"-0"' "${d}/head.rs"; then
  n="$(grep -nF '"-0"' "${d}/head.rs" | head -n 1 | cut -d: -f1)"
  echo "NG: #[cfg(test)] より前の ${n} 行目に \"-0\" がある"
  rc=1
fi

perl -e '
  local $/; my $src = <STDIN>;
  my $i = index($src, "let leftovers");
  if ($i < 0) { print "NG: let leftovers の行が無い\n"; exit 1; }
  my $j = index($src, ";", $i);
  my $stmt = substr($src, $i, ($j < 0 ? length($src) : $j) - $i);
  if ($stmt =~ /Command::new/) { print "NG: let leftovers の行に Command::new がある\n"; exit 1; }
  my %seen; my @names;
  while ($stmt =~ /\b([A-Za-z_][A-Za-z0-9_]*)\s*\(/g) { push @names, $1 unless $seen{$1}++; }
  my $bad = 0; my @checked;
  for my $n (@names) {
    next unless $src =~ /\bfn\s+\Q$n\E\b[^{;]*\{/g;
    my $start = pos($src) - 1;
    my $depth = 0; my $k = $start;
    for (; $k < length($src); $k++) {
      my $c = substr($src, $k, 1);
      if ($c eq "{") { $depth++; }
      elsif ($c eq "}") { $depth--; last if $depth == 0; }
    }
    my $body = substr($src, $start, $k - $start + 1);
    push @checked, $n;
    if ($body =~ /Command::new/) {
      print "NG: let leftovers の行で呼ぶ関数 $n の本体に Command::new がある\n";
      $bad = 1;
    }
    pos($src) = 0;
  }
  exit $bad;
' < "${d}/head.rs" || rc=1

exit "${rc}"
