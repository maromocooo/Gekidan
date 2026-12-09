#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s2-c2
# def-hash: sha256:fb5c11ef77c10263f1c5289ad733a20a1c3fab68e32678b1ebb4c74710d6e972
#
# 期限切れの動きを確かめるテストが、過ぎた日付に書き換えた写しで残っているかを、テストのソースを読んで確かめる。
# - Daihon: 写しの global-hotkey の期限を過ぎた日付に書き換え、data-pick="extend" が出ることを確かめるテストがある
# - Kantoku: spike_run_asks_what_to_do_with_an_overdue_spike_before_running と overdue_spike_prompts_and_notifies_once が残っている
# - 過ぎた日付に書き換えるテストはどれも、書き換える元が見つからなければ落ちる形（黙って進まない）
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

dirs=(
  "Daihon/crates/daihon-core/src"
  "Daihon/crates/daihon-core/tests"
  "Kantoku/crates/kantoku-cli/tests"
  "Kantoku/crates/kantoku-core/tests"
  "Sakka/tests"
)
for p in "${dirs[@]}"; do
  if [ ! -d "${p}" ]; then
    echo "NG: ${p} が無い"
    exit 1
  fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 起点の grep（読む範囲を決める。fixtures の見本そのものは除く）
grep -rln -e 'deadline' -e 'overdue' -e 'extend' -e '期限' "${dirs[@]}" 2>/dev/null \
  | grep '\.rs$' | grep -v '/fixtures/' > "${d}/files.txt"
if [ ! -s "${d}/files.txt" ]; then
  echo "NG: grep で読む元のテストが 1 つも見つからない"
  exit 1
fi

today="$(date +%Y-%m-%d)"

cat > "${d}/check.pl" <<'PERL'
use strict;
use warnings;
my ($today, $list) = @ARGV;
open(my $fh, '<', $list) or die;
my @files = map { chomp; $_ } <$fh>;
close $fh;

# 見本の原本と写しの spikes にある deadline: の行（書き換える元の文字列が今の写しにあるかを見る）
my %spike_lines;
for my $g ("Daihon/examples/v2/daihon/spikes/*.md",
           "Kantoku/crates/kantoku-cli/tests/fixtures/daihon-v2/daihon/spikes/*.md",
           "Kantoku/crates/kantoku-core/tests/fixtures/daihon/v2-example/daihon/spikes/*.md",
           "Sakka/tests/fixtures/example-v2/daihon/spikes/*.md") {
  for my $f (glob $g) {
    open(my $s, '<', $f) or next;
    while (my $l = <$s>) { chomp $l; $spike_lines{$l} = 1 if $l =~ /^deadline:/; }
    close $s;
  }
}

my $date = qr/\d{4}-\d{2}-\d{2}/;
sub past { my ($x) = @_; return $x lt $today; }

sub fn_body {
  my ($src, $name) = @_;
  return undef unless $src =~ /\bfn\s+\Q$name\E\s*\(/g;
  my $start = pos($src);
  my $open = index($src, '{', $start);
  return undef if $open < 0;
  my $depth = 0;
  for (my $i = $open; $i < length($src); $i++) {
    my $c = substr($src, $i, 1);
    $depth++ if $c eq '{';
    $depth-- if $c eq '}';
    return substr($src, $open, $i - $open + 1) if $depth == 0;
  }
  return undef;
}

# 書き換える元が見つからなければ落ちる形かどうか。合格なら説明、だめなら undef。
sub guarded {
  my ($code, $past) = @_;
  # 1) 元の文字列で置き換える: その文字列が今の写しにあり、置き換える前に contains で確かめている
  while ($code =~ /\.replace\(\s*"(deadline: ($date))"\s*,\s*(?:"deadline: \Q$past\E"|&?format!\("deadline: \{)/g) {
    my ($from) = ($1);
    return undef unless $spike_lines{$from};
    return "literal" if $code =~ /assert!\([^;]*contains\(\s*"\Q$from\E/s;
    return undef;
  }
  # 2) deadline: で始まる行を探す: 見つからなければ unwrap/expect で落ちるか、数を assert している
  if ($code =~ /starts_with\(\s*"deadline:"\s*\)/) {
    return "find-unwrap" if $code =~ /\.find\(\s*\|\s*\w+\s*\|\s*\w+\.starts_with\(\s*"deadline:"\s*\)\s*\)\s*\.(?:unwrap|expect)\s*\(/s;
    if ($code =~ /(\w+)\s*\+=\s*1/) {
      my $v = $1;
      return "count-assert" if $code =~ /assert_eq!\(\s*\Q$v\E\s*,\s*[1-9]/;
    }
  }
  return undef;
}

my ($ng, $daihon_ok, $rewrites) = (0, 0, 0);
my %need_kantoku = (
  "spike_run_asks_what_to_do_with_an_overdue_spike_before_running" => 0,
  "overdue_spike_prompts_and_notifies_once" => 0,
);

for my $f (@files) {
  open(my $s, '<', $f) or next;
  local $/; my $src = <$s>; close $s;

  if ($f =~ m{^Kantoku/}) {
    for my $n (keys %need_kantoku) {
      $need_kantoku{$n} = 1 if $src =~ /#\[test\]\s*(?:#\[[^\]]*\]\s*)*fn\s+\Q$n\E\s*\(/;
    }
  }

  my @parts = split /(?=#\[test\])/, $src;
  shift @parts unless $parts[0] =~ /^#\[test\]/;
  for my $chunk (@parts) {
    my ($name) = $chunk =~ /fn\s+(\w+)\s*\(/;
    $name //= "?";
    my @hits;
    # テストの中に直接書いた過ぎた日付の期限
    while ($chunk =~ /"deadline: ($date)/g) { push @hits, [$1, $chunk] if past($1); }
    # 期限を書き換える補助の関数に、過ぎた日付を渡している
    while ($chunk =~ /\b(\w*deadline\w*)\s*\(([^;]*?)"($date)"/g) {
      my ($fn, $d2) = ($1, $3);
      next unless past($d2);
      my $body = fn_body($src, $fn);
      if (!defined $body) { print "NG: ${f} の ${name} が呼ぶ ${fn} の中身が見つからない\n"; $ng = 1; next; }
      push @hits, [$d2, $body];
    }
    next unless @hits;
    for my $h (@hits) {
      my ($d3, $code) = @$h;
      $rewrites++;
      my $how = guarded($code, $d3);
      if (!defined $how) {
        print "NG: ${f} の ${name} は期限を ${d3} に書き換えるが、書き換える元が見つからないときに落ちる形になっていない\n";
        $ng = 1;
      }
    }
    if ($f =~ m{^Daihon/} && $chunk =~ /global-hotkey/
        && $chunk =~ /assert!\(\s*\w+\.contains\([^;]*data-pick=\\"extend\\"/s
        && grep { $_->[1] eq $chunk } @hits) {
      $daihon_ok = 1;
    }
  }
}

unless ($daihon_ok) {
  print "NG: Daihon に、写しの global-hotkey の期限を過ぎた日付に書き換えて data-pick=\"extend\" が出ることを確かめるテストが無い\n";
  $ng = 1;
}
for my $n (sort keys %need_kantoku) {
  unless ($need_kantoku{$n}) { print "NG: Kantoku のテスト ${n} が見つからない\n"; $ng = 1; }
}
if ($rewrites == 0) {
  print "NG: 期限を過ぎた日付に書き換えるテストが 1 つも見つからない\n";
  $ng = 1;
}
print "rewrites=${rewrites}\n";
exit($ng ? 1 : 0);
PERL

perl "${d}/check.pl" "${today}" "${d}/files.txt"
code=$?
if [ "${code}" -ne 0 ]; then
  exit 1
fi
echo "ok"
exit 0
