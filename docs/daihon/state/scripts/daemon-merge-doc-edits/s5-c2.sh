#!/usr/bin/env bash
# daihon-check: daemon-merge-doc-edits/s5-c2
# def-hash: sha256:6e80007d2a1c5b6428ef4bfba71e65d1951d74f4420360e6d6769d1047dd8e25
# ec4df2b からの Kantoku/crates の差分で、前からあるテストのコードが消えた・書き換わっていないこと、
# テストの名前が全部残っていること、#[ignore] を足していないことを確かめる（モデルは呼ばない）。
# オーナーが kantoku-prompt-not-arg の Q-e で認めた、偽のエージェントが頼みを読む 8 行の書き換えは、ファイルごとに 1 回だけ数えない。
set -u

base="ec4df2b"

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi
if ! git -C Kantoku rev-parse --verify -q "${base}^{commit}" >/dev/null 2>&1; then
  echo "Kantoku に ${base} の commit が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cat > "${d}/check.pl" <<'PERL'
use strict;
use warnings;

my $base = $ARGV[0];

sub git_out {
    my @cmd = ('git', '-C', 'Kantoku', @_);
    open(my $fh, '-|', @cmd) or die "git failed";
    local $/;
    my $s = <$fh>;
    close($fh);
    return defined $s ? $s : '';
}

# 文字列・文字・コメントを空白に置き換えた写しを作る（改行と長さは保つ）。
sub sanitize {
    my ($t) = @_;
    my $out = $t;
    my $n = length($t);
    my $blank = sub {
        my ($s, $e) = @_;
        for my $i ($s .. $e - 1) {
            substr($out, $i, 1) = ' ' unless substr($t, $i, 1) eq "\n";
        }
    };
    pos($t) = 0;
    while (pos($t) < $n) {
        my $p = pos($t);
        if ($t =~ /\G\/\//gc) {
            $t =~ /\G[^\n]*/gc;
            $blank->($p, pos($t));
        } elsif ($t =~ /\G\/\*/gc) {
            my $depth = 1;
            while ($depth > 0 && pos($t) < $n) {
                if ($t =~ /\G\/\*/gc) { $depth++; }
                elsif ($t =~ /\G\*\//gc) { $depth--; }
                else { $t =~ /\G[\s\S]/gc; }
            }
            $blank->($p, pos($t));
        } elsif ($t =~ /\G(?<![A-Za-z0-9_])b?r(#*)"/gc) {
            my $h = $1;
            if ($t =~ /\G[\s\S]*?"\Q$h\E/gc) { } else { pos($t) = $n; }
            $blank->($p, pos($t));
        } elsif ($t =~ /\G(?<![A-Za-z0-9_])b?"/gc) {
            if ($t =~ /\G(?:\\[\s\S]|[^\\"])*"/gc) { } else { pos($t) = $n; }
            $blank->($p, pos($t));
        } elsif ($t =~ /\G(?<![A-Za-z0-9_])b?'(?:\\(?:u\{[0-9a-fA-F]+\}|x[0-9a-fA-F]{2}|[^\n])|[^\\'\n])'/gc) {
            $blank->($p, pos($t));
        } else {
            $t =~ /\G[\s\S][^\/"'rb]*/gc;
        }
    }
    return $out;
}

sub line_of {
    my ($s, $off) = @_;
    return 1 + (substr($s, 0, $off) =~ tr/\n//);
}

sub close_of {
    my ($s, $open) = @_;
    my $depth = 0;
    my $n = length($s);
    for (my $i = $open; $i < $n; $i++) {
        my $c = substr($s, $i, 1);
        if ($c eq '{') { $depth++; }
        elsif ($c eq '}') { $depth--; return $i if $depth == 0; }
    }
    return $n - 1;
}

# テストのコードの行の集合（行番号 => 1）と、#[test] の付いた関数の名前の集合を返す。
sub analyze {
    my ($path, $text) = @_;
    my %lines;
    my %names;
    my $total = ($text =~ tr/\n//) + 1;
    if ($path =~ m{(^|/)tests/}) {
        $lines{$_} = 1 for 1 .. $total;
    }
    my $s = sanitize($text);
    while ($s =~ /#\s*\[\s*cfg\s*\(\s*test\s*\)\s*\]/g) {
        my $after = pos($s);
        if ($s =~ /\G\s*(?:#\s*\[[^\]]*\]\s*)*(?:pub(?:\s*\([^)]*\))?\s+)?mod\s+\w+\s*\{/gc) {
            my $open = pos($s) - 1;
            my $close = close_of($s, $open);
            my ($a, $b) = (line_of($s, $after), line_of($s, $close));
            $lines{$_} = 1 for $a .. $b;
        }
        pos($s) = $after;
    }
    while ($s =~ /#\s*\[\s*test\s*\]/g) {
        my $after = pos($s);
        if ($s =~ /\G[\s\S]*?\bfn\s+(\w+)/gc) {
            my $name = $1;
            $names{$name} = 1;
            if ($s =~ /\G[^{;]*\{/gc) {
                my $open = pos($s) - 1;
                my $close = close_of($s, $open);
                my ($a, $b) = (line_of($s, $after), line_of($s, $close));
                $lines{$_} = 1 for $a .. $b;
            }
        }
        pos($s) = $after;
    }
    return (\%lines, \%names);
}

my $bad = 0;

# 1) ec4df2b にあったテストの名前が、同じファイルに今も残っているか。
my @old_files = grep { /\.rs$/ } split /\n/, git_out('ls-tree', '-r', '--name-only', $base, '--', 'crates');
my $old_names_total = 0;
for my $f (@old_files) {
    my $old = git_out('show', "$base:$f");
    my (undef, $on) = analyze($f, $old);
    next unless %$on;
    $old_names_total += scalar(keys %$on);
    my $cur = '';
    if (-f "Kantoku/$f") {
        open(my $fh, '<', "Kantoku/$f") or die;
        local $/;
        $cur = <$fh>;
        close($fh);
    }
    my (undef, $cn) = analyze($f, $cur);
    for my $name (sort keys %$on) {
        next if $cn->{$name};
        print "NG: テストの名前 " . $name . " が " . $f . " から消えた\n";
        $bad = 1;
    }
}
print "INFO: ec4df2b のテストの名前の数 " . $old_names_total . "\n";

# 2) 差分の消えた行が、ec4df2b のファイルのテストのコードに当たらないか。#[ignore] を足した行が無いか。
my $diff = git_out('diff', '-U0', '--no-renames', '--no-color', '--no-ext-diff', $base, '--', 'crates');
my ($file, $oldp, $newp);
my ($oln, $nln) = (0, 0);
my %cache;
my $removed_total = 0;
# 数えない 8 行（前後の空白を除いた文。ファイルごとに 1 回だけ）。
my %allow;
for my $f ('crates/kantoku-core/tests/common/e2e.rs',
           'crates/kantoku-core/tests/parallel_parts.rs',
           'crates/kantoku-core/tests/clarify_and_notify.rs') {
    $allow{$f}{'for a in "$@"; do last="$a"; done'} = 1;
    $allow{$f}{'prompt="${{last#--print=}}"'} = 1;
}
$allow{'crates/kantoku-core/tests/phase1_capabilities.rs'}{'let worker_script = r##"for a in "$@"; do last="$a"; done'} = 1;
$allow{'crates/kantoku-core/tests/phase1_capabilities.rs'}{'prompt="${last#--print=}"'} = 1;
my $allowed_total = 0;
for my $l (split /\n/, $diff) {
    if ($l =~ /^diff --git /) { $oldp = undef; $newp = undef; $file = undef; next; }
    if ($l =~ /^--- (?:a\/(.*)|\/dev\/null)$/) { $oldp = $1; next; }
    if ($l =~ /^\+\+\+ (?:b\/(.*)|\/dev\/null)$/) { $newp = $1; $file = defined $newp ? $newp : $oldp; next; }
    if ($l =~ /^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@/) { $oln = $1; $nln = $2; next; }
    next unless defined $file && $file =~ /\.rs$/;
    if ($l =~ /^-/) {
        my $ln = $oln++;
        $removed_total++;
        next unless defined $oldp && $oldp =~ /\.rs$/;
        unless (exists $cache{$oldp}) {
            my ($tl) = analyze($oldp, git_out('show', "$base:$oldp"));
            $cache{$oldp} = $tl;
        }
        if ($cache{$oldp}{$ln}) {
            my $body = substr($l, 1);
            $body =~ s/^\s+//;
            my $trim = $body;
            $trim =~ s/\s+$//;
            if ($allow{$oldp} && $allow{$oldp}{$trim}) {
                $allow{$oldp}{$trim}--;
                $allowed_total++;
                next;
            }
            print "NG: テストのコードの行が消えた・書き換わった: " . $oldp . ":" . $ln . " " . $body . "\n";
            $bad = 1;
        }
    } elsif ($l =~ /^\+/) {
        my $ln = $nln++;
        if ($l =~ /^\+\s*#\s*\[\s*ignore\b/) {
            print "NG: #[ignore] を足した行がある: " . $file . ":" . $ln . "\n";
            $bad = 1;
        }
    }
}
print "INFO: 差分の消えた .rs の行の数 " . $removed_total . "\n";
print "INFO: 認められた書き換えとして数えなかった行の数 " . $allowed_total . "\n";
exit($bad ? 1 : 0);
PERL

perl "${d}/check.pl" "${base}"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: ${base} からの Kantoku/crates の差分で、テストのコードが守られていない（上の NG の行を参照）"
  exit 1
fi
echo "OK: ${base} のテストの名前は全部残り、テストのコードの消えた・書き換わった行も #[ignore] を足した行も無い"
exit 0
