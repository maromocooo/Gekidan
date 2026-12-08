#!/usr/bin/env bash
# daihon-check: sakka-test-steady/s1-c2
# def-hash: sha256:cde19ccfceaa79b3abba4a53ea647bedd2c956c864bb6d4388608f9eba1876b9
#
# Sakka/tests/cli.rs と Sakka/tests/readme.rs の、ファイルを書く・消す・名前を変える所を洗い出し、
# 共有の場所（CARGO_TARGET_TMPDIR・CARGO_MANIFEST_DIR・temp_dir など）へ書く所が
# 「最初の 1 回だけ（OnceLock など）」「別名で書いて rename」「テストごとに別の名前」のどれかに
# なっているかを確かめる。あわせて GIT_CONFIG_GLOBAL / GIT_CONFIG_NOSYSTEM と /dev/null の作りを確かめる。
set -u

CLI="Sakka/tests/cli.rs"
README="Sakka/tests/readme.rs"
if [ ! -f "${CLI}" ] || [ ! -f "${README}" ]; then
  if [ ! -d Sakka/src ]; then
    echo "Sakka のサブモジュールが取り出されていないので確かめられない"
    exit 77
  fi
  echo "NG: ${CLI} か ${README} が無い"
  exit 1
fi
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cat > "${d}/scan.pl" <<'PERL'
use strict;
use warnings;
use utf8;
binmode(STDOUT, ':encoding(UTF-8)');

my $ng = 0;
sub ng { my ($m) = @_; print "NG: " . $m . "\n"; $ng = 1; }

sub slurp {
    my ($p) = @_;
    open(my $fh, '<:encoding(UTF-8)', $p) or die "open " . $p;
    local $/;
    my $t = <$fh>;
    close $fh;
    return $t;
}

# 文字列・文字・コメントを空白にした写し（位置は元と同じ）
sub strip {
    my ($s) = @_;
    my @c = split(//, $s);
    my $n = scalar(@c);
    my @o = @c;
    my $blank = sub { my ($a, $b) = @_; for my $k ($a .. $b) { $o[$k] = ' ' unless $c[$k] eq "\n"; } };
    my $i = 0;
    while ($i < $n) {
        my $ch = $c[$i];
        my $prev = $i > 0 ? $c[$i - 1] : ' ';
        if ($ch eq '/' && $i + 1 < $n && $c[$i + 1] eq '/') {
            my $j = $i; $j++ while ($j < $n && $c[$j] ne "\n");
            $blank->($i, $j - 1); $i = $j; next;
        }
        if ($ch eq '/' && $i + 1 < $n && $c[$i + 1] eq '*') {
            my $depth = 0; my $j = $i;
            while ($j < $n) {
                if ($c[$j] eq '/' && $j + 1 < $n && $c[$j + 1] eq '*') { $depth++; $j += 2; next; }
                if ($c[$j] eq '*' && $j + 1 < $n && $c[$j + 1] eq '/') { $depth--; $j += 2; last if $depth == 0; next; }
                $j++;
            }
            $blank->($i, $j - 1); $i = $j; next;
        }
        if ($prev !~ /[A-Za-z0-9_]/ && ($ch eq 'r' || ($ch eq 'b' && $i + 1 < $n && $c[$i + 1] eq 'r'))) {
            my $j = $ch eq 'b' ? $i + 2 : $i + 1;
            my $h = 0;
            while ($j < $n && $c[$j] eq '#') { $h++; $j++; }
            if ($j < $n && $c[$j] eq '"') {
                my $end = '"' . ('#' x $h);
                my $k = $j + 1;
                while ($k < $n) {
                    if ($c[$k] eq '"' && join('', @c[$k .. ($k + $h < $n ? $k + $h : $n - 1)]) eq $end) { last; }
                    $k++;
                }
                my $last = $k + $h;
                $blank->($i, $last); $i = $last + 1; next;
            }
        }
        if ($ch eq '"') {
            my $j = $i + 1;
            while ($j < $n && $c[$j] ne '"') { $j += ($c[$j] eq '\\') ? 2 : 1; }
            $blank->($i, $j); $i = $j + 1; next;
        }
        if ($ch eq "'") {
            if ($i + 2 < $n && $c[$i + 1] ne '\\' && $c[$i + 2] eq "'") { $blank->($i, $i + 2); $i += 3; next; }
            if ($i + 1 < $n && $c[$i + 1] eq '\\') {
                my $j = $i + 2; $j++ while ($j < $n && $c[$j] ne "'" && $j < $i + 12);
                if ($j < $n && $c[$j] eq "'") { $blank->($i, $j); $i = $j + 1; next; }
            }
        }
        $i++;
    }
    return join('', @o);
}

sub match_close {
    my ($s, $open) = @_;
    my $oc = substr($s, $open, 1);
    my $cc = $oc eq '(' ? ')' : ($oc eq '{' ? '}' : ']');
    my $depth = 0;
    for (my $k = $open; $k < length($s); $k++) {
        my $x = substr($s, $k, 1);
        if ($x eq '(' || $x eq '{' || $x eq '[') { $depth++; }
        elsif ($x eq ')' || $x eq '}' || $x eq ']') { $depth--; return $k if $depth == 0; }
    }
    return length($s) - 1;
}

# 引数を上の層のカンマで分ける。[開始, 終わり] の組を返す
sub split_args {
    my ($s, $open, $close) = @_;
    my @r; my $depth = 0; my $st = $open + 1;
    for (my $k = $open + 1; $k < $close; $k++) {
        my $x = substr($s, $k, 1);
        if ($x eq '(' || $x eq '{' || $x eq '[') { $depth++; }
        elsif ($x eq ')' || $x eq '}' || $x eq ']') { $depth--; }
        elsif ($x eq '<') { }
        elsif ($x eq ',' && $depth == 0) { push @r, [$st, $k]; $st = $k + 1; }
    }
    push @r, [$st, $close] if $close > $st && substr($s, $st, $close - $st) =~ /\S/;
    return @r;
}

my $SHARED_BASE = qr/CARGO_TARGET_TMPDIR|CARGO_MANIFEST_DIR|CARGO_BIN_EXE|env::temp_dir|current_dir\s*\(|current_exe\s*\(|"\/(?!dev\/null")/;
my $UNIQUE = qr/thread::current|fetch_add|Atomic[A-Z]\w*|NamedTempFile|tempfile::|tempdir\s*\(|Builder::new|ThreadId/;
my $GUARD_CALL = qr/\b(?:get_or_init|get_or_try_init|call_once|call_once_force|LazyLock::new|LazyCell::new|Lazy::new|lazy_static!)\s*[\(\{]/;

my %files = (cli => $ARGV[0], readme => $ARGV[1]);
my @sites;
my $total_sites = 0;

for my $key (sort keys %files) {
    my $path = $files{$key};
    my $orig = slurp($path);
    my $code = strip($orig);
    my $len = length($code);

    # 関数を集める
    my @fns;
    while ($code =~ /\bfn\s+(\w+)\s*(?:<[^>{(]*>)?\s*\(/g) {
        my $name = $1;
        my $fstart = $-[0];
        my $po = $+[0] - 1;
        my $pc = match_close($code, $po);
        my $bo = index($code, '{', $pc);
        my $semi = index($code, ';', $pc);
        next if $bo < 0 || ($semi >= 0 && $semi < $bo);
        my $bc = match_close($code, $bo);
        my $ret = substr($code, $pc + 1, $bo - $pc - 1);
        my @params;
        for my $a (split_args($code, $po, $pc)) {
            my $t = substr($code, $a->[0], $a->[1] - $a->[0]);
            push @params, ($t =~ /^\s*(?:mut\s+)?(\w+)\s*:/ ? $1 : '');
        }
        my $is_test = substr($code, ($fstart > 200 ? $fstart - 200 : 0), ($fstart > 200 ? 200 : $fstart)) =~ /#\[test\]\s*$/ ? 1 : 0;
        push @fns, { name => $name, start => $fstart, bo => $bo, bc => $bc, ret => $ret, params => \@params, test => $is_test };
    }
    my $enclosing = sub {
        my ($off) = @_;
        my $best;
        for my $f (@fns) {
            if ($off > $f->{bo} && $off < $f->{bc}) {
                $best = $f if !defined($best) || $f->{bo} > $best->{bo};
            }
        }
        return $best;
    };

    # 「最初の 1 回だけ」の囲い（get_or_init などの引数の中）
    my @guard_spans;
    while ($code =~ /$GUARD_CALL/g) {
        my $o = $+[0] - 1;
        push @guard_spans, [$o, match_close($code, $o)];
    }
    my $in_guard = sub { my ($off) = @_; for my $g (@guard_spans) { return 1 if $off > $g->[0] && $off < $g->[1]; } return 0; };

    # 共有の場所を返す関数・定数
    my @shared_names;
    for my $f (@fns) {
        my $body = substr($orig, $f->{bo}, $f->{bc} - $f->{bo});
        my $r = $f->{ret};
        if ($r =~ /->\s*(?:PathBuf|&(?:'static\s+)?Path|String|&(?:'static\s+)?str|OsString)\s*$/ && $body =~ $SHARED_BASE && $body !~ /tempdir\s*\(/) {
            push @shared_names, $f->{name};
        }
    }
    while ($code =~ /^\s*(?:pub\s+)?(?:const|static)\s+(\w+)\s*:[^=]*=/mg) {
        my $nm = $1; my $st = $-[0];
        my $end = index($code, ';', $st);
        my $txt = substr($orig, $st, $end - $st);
        push @shared_names, $nm if $txt =~ $SHARED_BASE;
    }
    my $shared_fn_re = @shared_names ? join('|', map { quotemeta } @shared_names) : '(?!x)x';

    # 関数ごとの共有の変数（let の右辺に共有の場所が入るもの）と、その定義の文
    my %shared_vars;
    for my $f (@fns) {
        my %v;
        my $bstr = substr($code, $f->{bo}, $f->{bc} - $f->{bo});
        for my $pass (1 .. 3) {
            while ($bstr =~ /\blet\s+([^=;]+?)\s*=(?![=>])([^;]*);/g) {
                my ($pat, $es, $ee) = ($1, $-[2], $+[2]);
                my $expr = substr($orig, $f->{bo} + $es, $ee - $es);
                my $vre = %v ? join('|', map { quotemeta } keys %v) : '(?!x)x';
                if ($expr =~ $SHARED_BASE || $expr =~ /\b(?:$shared_fn_re)\b/ || $expr =~ /\b(?:$vre)\b/) {
                    my $p = $pat; $p =~ s/:.*$//s;
                    for my $id ($p =~ /\b([a-z_][a-z0-9_]*)\b/g) {
                        next if $id eq 'mut' || $id eq '_';
                        my $chain = $expr;
                        for my $k (keys %v) { $chain .= ' ' . $v{$k} if $expr =~ /\b\Q$k\E\b/; }
                        $v{$id} = $chain;
                    }
                }
            }
        }
        $shared_vars{$f->{start}} = \%v;
    }

    my $is_shared = sub {
        my ($f, $txt) = @_;
        return (1, $txt) if $txt =~ $SHARED_BASE || $txt =~ /\b(?:$shared_fn_re)\s*\(/ || ($txt =~ /\b(?:$shared_fn_re)\b/ && $txt !~ /\(/);
        return (0, '') unless $f;
        my $v = $shared_vars{$f->{start}};
        for my $k (keys %$v) { return (1, $txt . ' ' . $v->{$k}) if $txt =~ /\b\Q$k\E\b/; }
        return (0, '');
    };

    # 書く所を集める
    my @writes;
    while ($code =~ /\b(?:std::)?fs::(write|copy|rename|remove_file|remove_dir|remove_dir_all|create_dir|create_dir_all|hard_link|set_permissions)\s*\(/g) {
        push @writes, { kind => "fs::$1", open => $+[0] - 1, at => $-[0], dest_idx => ($1 =~ /^(copy|rename|hard_link)$/ ? 1 : 0) };
    }
    while ($code =~ /\bFile::create(?:_new)?\s*\(/g) { push @writes, { kind => 'File::create', open => $+[0] - 1, at => $-[0], dest_idx => 0 }; }
    while ($code =~ /\.open\s*\(/g) {
        my ($o, $a) = ($+[0] - 1, $-[0]);
        my $ls = rindex($code, ';', $a);
        if (substr($code, $ls + 1, $a - $ls) =~ /OpenOptions/) { push @writes, { kind => 'OpenOptions', open => $o, at => $a, dest_idx => 0 }; }
    }
    while ($code =~ /\.persist(?:_noclobber)?\s*\(/g) { push @writes, { kind => 'persist', open => $+[0] - 1, at => $-[0], dest_idx => 0 }; }
    while ($code =~ /Command::new\s*\(\s*/g) {
        my $a = $-[0];
        my $lit = substr($orig, $+[0], 12);
        next unless $lit =~ /^"(?:cp|mv|rm|chmod|touch|ln|tee|install)"/;
        my $ls = index($code, ';', $a);
        push @writes, { kind => 'Command ' . $lit, open => -1, at => $a, stmt_end => $ls, dest_idx => -1 };
    }

    # 補助の関数のうち、引数の場所へ書くもの（どの引数か）
    my %writer_params;
    my $changed = 1;
    my %helper_calls;
    while ($changed) {
        $changed = 0;
        for my $f (@fns) {
            my @p = @{ $f->{params} };
            next unless @p;
            my @dests;
            for my $w (@writes) {
                next unless $w->{at} > $f->{bo} && $w->{at} < $f->{bc};
                if ($w->{open} >= 0) {
                    my $c = match_close($code, $w->{open});
                    my @a = split_args($code, $w->{open}, $c);
                    push @dests, substr($orig, $a[$w->{dest_idx}][0], $a[$w->{dest_idx}][1] - $a[$w->{dest_idx}][0]) if $a[$w->{dest_idx}];
                }
            }
            for my $h (keys %writer_params) {
                my $bstr = substr($code, $f->{bo}, $f->{bc} - $f->{bo});
                while ($bstr =~ /\b\Q$h\E\s*\(/g) {
                    my $o = $f->{bo} + $+[0] - 1;
                    my @a = split_args($code, $o, match_close($code, $o));
                    for my $ix (keys %{ $writer_params{$h} }) {
                        push @dests, substr($orig, $a[$ix][0], $a[$ix][1] - $a[$ix][0]) if $a[$ix];
                    }
                }
            }
            for my $ix (0 .. $#p) {
                next if $p[$ix] eq '';
                next if $writer_params{ $f->{name} } && $writer_params{ $f->{name} }{$ix};
                if (grep { /\b\Q$p[$ix]\E\b/ } @dests) { $writer_params{ $f->{name} }{$ix} = 1; $changed = 1; }
            }
        }
    }

    my %fn_ok_cache;
    my $fn_guarded;
    $fn_guarded = sub {
        my ($f, $depth) = @_;
        return 0 if $depth > 4;
        # f を呼ぶ所がどれも「最初の 1 回だけ」の囲いの中なら、f の中の書き込みも 1 回だけ
        my @occ;
        while ($code =~ /\b\Q$f->{name}\E\b/g) {
            my $o = $-[0];
            next if $o == index($code, $f->{name}, $f->{start}) && $o < $f->{bo};
            push @occ, $o;
        }
        return 0 unless @occ;
        for my $o (@occ) {
            next if $in_guard->($o);
            my $g = $enclosing->($o);
            return 0 unless $g && $g != $f && $fn_guarded->($g, $depth + 1);
        }
        return 1;
    };

    my $check_shared = sub {
        my ($f, $at, $kind, $chain, $label) = @_;
        return if $kind =~ /create_dir/;
        return if $in_guard->($at);
        return if $chain =~ $UNIQUE;
        if ($f) {
            my $body = substr($code, $f->{bo}, $f->{bc} - $f->{bo});
            return if $kind ne 'fs::rename' && $body =~ /\bfs::rename\s*\(|\.persist(?:_noclobber)?\s*\(/;
            return if $fn_guarded->($f, 0);
        } else {
            my $ls = rindex($code, ';', $at);
            my $stmt = substr($code, $ls + 1, $at - $ls);
            return if $stmt =~ /\b(?:static|lazy_static)\b/ && $stmt =~ /Lazy|Once|lazy_static/;
        }
        ng($label);
    };

    for my $w (@writes) {
        my $f = $enclosing->($w->{at});
        my $line = 1 + (() = substr($orig, 0, $w->{at}) =~ /\n/g);
        my $where = $files{$key} . ':' . $line . ' (' . ($f ? $f->{name} : 'top') . ', ' . $w->{kind} . ')';
        $total_sites++;
        push @sites, $where;
        my $dest;
        if ($w->{open} >= 0) {
            my $c = match_close($code, $w->{open});
            my @a = split_args($code, $w->{open}, $c);
            next unless $a[$w->{dest_idx}];
            $dest = substr($orig, $a[$w->{dest_idx}][0], $a[$w->{dest_idx}][1] - $a[$w->{dest_idx}][0]);
            if ($w->{kind} eq 'fs::rename' || $w->{kind} eq 'fs::copy' || $w->{kind} eq 'fs::hard_link') {
                # rename の元を共有の場所から消すのも見る
                my $src = substr($orig, $a[0][0], $a[0][1] - $a[0][0]);
                my ($s2) = $is_shared->($f, $src);
                $dest .= ' ' . $src if $s2 && $w->{kind} eq 'fs::rename';
            }
        } else {
            $dest = substr($orig, $w->{at}, $w->{stmt_end} - $w->{at});
        }
        my ($sh, $chain) = $is_shared->($f, $dest);
        next unless $sh;
        next if $w->{kind} eq 'fs::rename';
        $check_shared->($f, $w->{at}, $w->{kind}, $chain,
            $where . ' が、全部のテストで共有する場所 (' . substr($dest =~ s/\s+/ /gr, 0, 80) . ') を、1 回だけ・別名で書いて名前を変える・テストごとに別の名前、のどれでもない形で書いている');
    }

    # 補助の関数を呼ぶ所で、書き込む引数に共有の場所を渡していないか
    for my $h (keys %writer_params) {
        my @calls;
        while ($code =~ /\b\Q$h\E\s*\(/g) { push @calls, [$+[0] - 1, $-[0]]; }
        for my $cl (@calls) {
            my ($o, $at) = @$cl;
            my $before = substr($code, ($at > 3 ? $at - 3 : 0), ($at > 3 ? 3 : $at));
            next if $before =~ /fn\s*$/;
            my $f = $enclosing->($at);
            my @a = split_args($code, $o, match_close($code, $o));
            for my $ix (keys %{ $writer_params{$h} }) {
                next unless $a[$ix];
                my $txt = substr($orig, $a[$ix][0], $a[$ix][1] - $a[$ix][0]);
                my ($sh, $chain) = $is_shared->($f, $txt);
                next unless $sh;
                my $line = 1 + (() = substr($orig, 0, $at) =~ /\n/g);
                $check_shared->($f, $at, 'helper', $chain,
                    $files{$key} . ':' . $line . ' (' . ($f ? $f->{name} : 'top') . ') が、書き込む補助の関数 ' . $h . ' に共有の場所 (' . substr($txt =~ s/\s+/ /gr, 0, 80) . ') を渡している');
            }
        }
    }

    next unless $key eq 'cli';

    # sakka と git を起動する補助の関数の GIT_CONFIG_GLOBAL / GIT_CONFIG_NOSYSTEM
    my (@sakka_runner, @git_runner);
    for my $f (@fns) {
        next if $f->{test};
        my $body = substr($orig, $f->{bo}, $f->{bc} - $f->{bo});
        push @sakka_runner, $f if $body =~ /Command::new\s*\(\s*BIN\b|CARGO_BIN_EXE_sakka/;
        push @git_runner, $f if $body =~ /Command::new\s*\(\s*"git"/;
    }
    my $env_ok = sub {
        my ($f) = @_;
        my $body = substr($orig, $f->{bo}, $f->{bc} - $f->{bo});
        my $g = 0;
        while ($body =~ /"GIT_CONFIG_GLOBAL"\s*,\s*([^)]*(?:\([^)]*\))?[^)]*)\)/g) {
            my $v = $1;
            $g = 1 if $v !~ /\/dev\/null/;
        }
        my $s = $body =~ /"GIT_CONFIG_NOSYSTEM"\s*,\s*"1"/ ? 1 : 0;
        return ($g, $s);
    };
    if (!@sakka_runner) {
        ng('cli.rs に sakka を起動する補助の関数が見つからない');
    }
    for my $f (@sakka_runner) {
        my ($g, $s) = $env_ok->($f);
        ng('sakka を起動する補助の関数 ' . $f->{name} . ' が GIT_CONFIG_GLOBAL にテスト用の設定を指定していない') unless $g;
        ng('sakka を起動する補助の関数 ' . $f->{name} . ' が GIT_CONFIG_NOSYSTEM=1 を付けていない') unless $s;
    }
    my $git_ok = 0;
    for my $f (@git_runner) {
        my ($g, $s) = $env_ok->($f);
        $git_ok = 1 if $g && $s;
    }
    ng('git を起動する補助の関数のどれも、GIT_CONFIG_GLOBAL にテスト用の設定を指定して GIT_CONFIG_NOSYSTEM=1 を付けていない') unless $git_ok;

    # テスト用の設定に名義（name と email）が入っている
    my $has_ident = 0;
    while ($orig =~ /"((?:[^"\\]|\\.)*)"/sg) {
        my $s = $1;
        $has_ident = 1 if $s =~ /\[user\]/ && $s =~ /name\s*=[ \t]*[^\s\\]/ && $s =~ /email\s*=[ \t]*[^\s\\]/;
    }
    if (!$has_ident) {
        my $dir = $files{cli}; $dir =~ s{/[^/]*$}{};
        for my $p (glob($dir . '/*gitconfig* ' . $dir . '/fixtures/*gitconfig* ' . $dir . '/*/*gitconfig*')) {
            next unless -f $p;
            my $t = slurp($p);
            $has_ident = 1 if $t =~ /\[user\]/ && $t =~ /name\s*=[ \t]*[^\s\\]/ && $t =~ /email\s*=[ \t]*[^\s\\]/;
        }
    }
    ng('テスト用の git の設定に名義（[user] の name と email）が見つからない') unless $has_ident;

    # 名義なしを試すテストが GIT_CONFIG_GLOBAL を /dev/null にしている
    my $devnull = 0;
    for my $f (@fns) {
        next unless $f->{test};
        my $body = substr($orig, $f->{bo}, $f->{bc} - $f->{bo});
        $devnull = 1 if $body =~ /"GIT_CONFIG_GLOBAL"\s*,\s*"\/dev\/null"/;
    }
    ng('名義なしを試すテストで GIT_CONFIG_GLOBAL を /dev/null にしている所が無い') unless $devnull;
}

print "書く・消す・名前を変える所: " . $total_sites . " か所\n";
ng('cli.rs に、ファイルを書く所が 1 つも見つからない（読み取りが壊れている）') if $total_sites == 0;
exit($ng ? 1 : 0);
PERL

perl "${d}/scan.pl" "${CLI}" "${README}"
code=$?
if [ "${code}" -ne 0 ]; then
  exit 1
fi
exit 0
