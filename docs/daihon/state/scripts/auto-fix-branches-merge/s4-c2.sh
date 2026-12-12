#!/usr/bin/env bash
# daihon-check: auto-fix-branches-merge/s4-c2
# def-hash: sha256:81e0c8fb7a66ac2bc9e89b2ab53945bab44a573ba042055b9ae46f7199be4474
#
# Kantoku の 2f6e6a0 にあったテストのコードを、今のものと比べる。
# - git -C Kantoku diff 2f6e6a0 -- crates の消えた行のうち、テストのコードの行
#   （tests/ の下の .rs、#[cfg(test)] の付いた mod の中、#[test] の付いた関数の中。2f6e6a0 のファイルで決める）が無い
#   ただし kantoku-prompt-not-arg の Q-e で認めた 8 行（決めたファイルで決めた中身の消えた行。各ファイルで 1 回ずつ）は数えない
# - 2f6e6a0 の各ファイルの #[test] の関数の名前が、今の同じファイルに全部残っている
# - 差分に #[ignore] を足した行が無い
set -u

base="2f6e6a0"

if ! command -v git >/dev/null 2>&1; then
  echo "git が無いので確かめられない" >&2
  exit 77
fi
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi
if ! git -C Kantoku cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "Kantoku に ${base} の commit が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cat > "${d}/check.pl" <<'PERL'
use strict;
use warnings;

my $base = $ARGV[0];
my $repo = 'Kantoku';

sub run_git {
  my @args = @_;
  open(my $p, '-|', 'git', '-C', $repo, @args) or die "git failed\n";
  local $/;
  my $o = <$p>;
  close($p);
  die "git @args failed\n" if $? != 0;
  $o = '' unless defined $o;
  return $o;
}

sub is_tests_file {
  my ($path) = @_;
  return $path =~ m{(^|/)tests/} && $path =~ /\.rs$/;
}

# Rust のソースを読み、テストのコードの行（#[cfg(test)] の mod と #[test] の関数）と、
# #[test] の関数の名前を返す。文字列・コメント・文字のリテラルの中は読み飛ばす。
sub analyze {
  my ($s) = @_;
  utf8::decode($s);
  my $n = length $s;
  my ($i, $line, $depth) = (0, 1, 0);
  my ($p_test, $p_cfg, $attr_line, $fname, $sawmod) = (0, 0, 0, '', 0);
  my @open;
  my %lines;
  my %names;
  my $reset = sub { ($p_test, $p_cfg, $attr_line, $fname, $sawmod) = (0, 0, 0, '', 0); };
  while ($i < $n) {
    my $c = substr($s, $i, 1);
    if ($c eq "\n") { $line++; $i++; next; }
    my $c2 = substr($s, $i, 2);
    if ($c2 eq '//') {
      my $j = index($s, "\n", $i);
      $j = $n if $j < 0;
      $i = $j;
      next;
    }
    if ($c2 eq '/*') {
      my $lvl = 1;
      $i += 2;
      while ($i < $n && $lvl > 0) {
        my $t = substr($s, $i, 2);
        if ($t eq '/*') { $lvl++; $i += 2; }
        elsif ($t eq '*/') { $lvl--; $i += 2; }
        else { $line++ if substr($s, $i, 1) eq "\n"; $i++; }
      }
      next;
    }
    my $prev = $i > 0 ? substr($s, $i - 1, 1) : ' ';
    if ($c eq 'r') {
      my $okprev = ($prev !~ /[A-Za-z0-9_]/)
        || ($prev eq 'b' && ($i < 2 || substr($s, $i - 2, 1) !~ /[A-Za-z0-9_]/));
      if ($okprev) {
        pos($s) = $i;
        if ($s =~ /\Gr(#*)"/gc) {
          my $endm = '"' . $1;
          my $j = index($s, $endm, pos($s));
          $j = $n - length($endm) if $j < 0;
          my $body = substr($s, $i, $j + length($endm) - $i);
          $line += ($body =~ tr/\n//);
          $i = $j + length($endm);
          next;
        }
      }
    }
    if ($c eq '"') {
      $i++;
      while ($i < $n) {
        my $t = substr($s, $i, 1);
        if ($t eq '\\') {
          $line++ if substr($s, $i + 1, 1) eq "\n";
          $i += 2;
          next;
        }
        $line++ if $t eq "\n";
        $i++;
        last if $t eq '"';
      }
      next;
    }
    if ($c eq "'") {
      if (substr($s, $i + 1, 1) eq '\\') {
        my $j = index($s, "'", $i + 3);
        $j = $n - 1 if $j < 0;
        $i = $j + 1;
        next;
      }
      if (substr($s, $i + 2, 1) eq "'") { $i += 3; next; }
      $i++;
      next;
    }
    if ($c eq '#') {
      pos($s) = $i;
      if ($s =~ /\G#!?\[/gc) {
        my $start = $i;
        my $j = pos($s);
        my $lvl = 1;
        while ($j < $n && $lvl > 0) {
          my $t = substr($s, $j, 1);
          if ($t eq '[') { $lvl++; }
          elsif ($t eq ']') { $lvl--; }
          elsif ($t eq '"') {
            $j++;
            while ($j < $n && substr($s, $j, 1) ne '"') {
              $j++ if substr($s, $j, 1) eq '\\';
              $j++;
            }
          }
          $j++;
        }
        my $attr = substr($s, $start, $j - $start);
        my $inner = $attr;
        $inner =~ s/^#!?\[//;
        $inner =~ s/\]$//;
        $inner =~ s/\s+//g;
        $attr_line = $line if $attr_line == 0;
        $p_test = 1 if $inner eq 'test';
        $p_cfg = 1 if $inner eq 'cfg(test)';
        $line += ($attr =~ tr/\n//);
        $i = $j;
        next;
      }
    }
    if ($c =~ /[A-Za-z_]/ && $prev !~ /[A-Za-z0-9_]/) {
      pos($s) = $i;
      $s =~ /\G([A-Za-z_][A-Za-z0-9_]*)/gc;
      my $w = $1;
      $i = pos($s);
      if ($w eq 'fn' && $p_test && $fname eq '') {
        if ($s =~ /\G(\s+)(?:r#)?([A-Za-z_][A-Za-z0-9_]*)/gc) {
          my $ws = $1;
          $fname = $2;
          $line += ($ws =~ tr/\n//);
          $i = pos($s);
        }
      }
      $sawmod = 1 if $w eq 'mod' && $p_cfg;
      next;
    }
    if ($c eq '{') {
      $depth++;
      if ($p_test && $fname ne '') {
        push @open, [$depth, $attr_line, $fname];
      } elsif ($p_cfg && $sawmod) {
        push @open, [$depth, $attr_line, ''];
      }
      $reset->();
      $i++;
      next;
    }
    if ($c eq '}') {
      if (@open && $open[-1][0] == $depth) {
        my $r = pop @open;
        $lines{$_} = 1 for ($r->[1] .. $line);
        $names{$r->[2]} = 1 if $r->[2] ne '';
      }
      $depth--;
      $reset->();
      $i++;
      next;
    }
    if ($c eq ';') { $reset->(); $i++; next; }
    $i++;
  }
  return (\%lines, \%names);
}

my %cache;
sub old_info {
  my ($path) = @_;
  unless (exists $cache{$path}) {
    my $src = run_git('show', "$base:$path");
    my ($l, $nm) = analyze($src);
    $cache{$path} = [$l, $nm];
  }
  return @{ $cache{$path} };
}

my $ng = 0;
my @msgs;

# 1. 差分の消えた行と足した行
my $diff = run_git('diff', '-U0', '--no-renames', '--no-ext-diff', '--no-color', $base, '--', 'crates');
my ($oldp, $newp) = ('', '');
my ($ro, $rn, $on, $nn) = (0, 0, 0, 0);
my ($removed_test, $added_ignore) = (0, 0);
# オーナーが Q-e で認めた、偽のエージェントが頼みを読む 8 行（前後の空白を除いて比べ、各ファイルで 1 回だけ数えない）
my %allow;
for my $f ('crates/kantoku-core/tests/common/e2e.rs',
           'crates/kantoku-core/tests/parallel_parts.rs',
           'crates/kantoku-core/tests/clarify_and_notify.rs') {
  $allow{$f} = { 'for a in "$@"; do last="$a"; done' => 1,
                 'prompt="${{last#--print=}}"' => 1 };
}
$allow{'crates/kantoku-core/tests/phase1_capabilities.rs'} = {
  'let worker_script = r##"for a in "$@"; do last="$a"; done' => 1,
  'prompt="${last#--print=}"' => 1 };
my $allowed_used = 0;
for my $l (split /\n/, $diff) {
  if ($ro > 0 || $rn > 0) {
    my $k = substr($l, 0, 1);
    if ($k eq '-') {
      if ($oldp =~ /\.rs$/) {
        my $hit = is_tests_file($oldp);
        if (!$hit) { my ($ln) = old_info($oldp); $hit = $ln->{$on}; }
        if ($hit) {
          my $t = substr($l, 1);
          $t =~ s/^\s+//;
          $t =~ s/\s+$//;
          if (exists $allow{$oldp} && $allow{$oldp}{$t}) {
            $allow{$oldp}{$t}--;
            $allowed_used++;
            $hit = 0;
          }
        }
        if ($hit) {
          $removed_test++;
          push @msgs, "テストのコードの行が消えた・書き換わった: $oldp:$on" if $removed_test <= 5;
        }
      }
      $on++; $ro--;
    } elsif ($k eq '+') {
      if ($newp =~ /\.rs$/ && substr($l, 1) =~ /^\s*(?:#!?\[[^\]]*\]\s*)*#\s*\[\s*ignore\b/) {
        $added_ignore++;
        push @msgs, "差分に #[ignore] を足した行がある: $newp:$nn" if $added_ignore <= 5;
      }
      $nn++; $rn--;
    }
    next;
  }
  if ($l =~ /^diff --git /) { ($oldp, $newp) = ('', ''); next; }
  if ($l =~ m{^--- (?:a/(.*)|/dev/null)$}) { $oldp = defined $1 ? $1 : ''; next; }
  if ($l =~ m{^\+\+\+ (?:b/(.*)|/dev/null)$}) { $newp = defined $1 ? $1 : ''; next; }
  if ($l =~ /^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@/) {
    $on = $1; $ro = defined $2 ? $2 : 1;
    $nn = $3; $rn = defined $4 ? $4 : 1;
    next;
  }
}

# 2. #[test] の関数の名前
my @files = grep { /\.rs$/ } split /\n/, run_git('ls-tree', '-r', '--name-only', $base, '--', 'crates');
my ($oldcount, $missing) = (0, 0);
for my $f (@files) {
  my (undef, $nm) = old_info($f);
  my @names = sort keys %$nm;
  next unless @names;
  $oldcount += scalar @names;
  my %now;
  my $cur = "$repo/$f";
  if (-f $cur) {
    open(my $fh, '<', $cur) or die "cannot read $cur\n";
    local $/;
    my $src = <$fh>;
    close($fh);
    my (undef, $nn2) = analyze(defined $src ? $src : '');
    %now = %$nn2;
  }
  for my $t (@names) {
    next if $now{$t};
    $missing++;
    push @msgs, "テストの名前が今は無い: $f の $t" if $missing <= 5;
  }
}

if ($removed_test > 0 || $added_ignore > 0 || $missing > 0) {
  my $sum = "消えた・書き換わったテストの行 $removed_test 行、足した #[ignore] $added_ignore 行、無くなったテストの名前 $missing 件";
  print 'NG: ' . $sum . '（' . join(' / ', @msgs) . "）\n";
  exit 1;
}
print "OK: $base のテスト $oldcount 件の名前が全部残り、テストの行の削除・書き換え（認めた $allowed_used 行を除く）と #[ignore] の追加は無い\n";
exit 0;
PERL

perl "${d}/check.pl" "${base}"
code=$?
if [ "${code}" -ne 0 ] && [ "${code}" -ne 1 ]; then
  echo "NG: 差分とテストの名前を読み取れなかった（終了コード ${code}）"
  exit 1
fi
exit "${code}"
