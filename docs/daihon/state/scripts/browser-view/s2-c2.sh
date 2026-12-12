#!/usr/bin/env bash
# daihon-check: browser-view/s2-c2
# def-hash: sha256:97e6caf65b4a8ea28357c84d1e7faf8e6c1e4398e1d3206ad03c28454cb1b16a
# s1-c1 の下ごしらえ（見本を写して commit し、1 回目の view）、s2-c1 の操作（commit しない変更 4 件と
# --visit-gap 2s の view）、s2-c3 の操作（間をあけずに view2）を踏んでから、s2-c2 の操作（3 秒あけて view3、
# --since HEAD で since）を踏み、view3.txt は「前回見たときからの変更」が変更なしで一覧に印の付いた行が無く、
# since.txt には HEAD と比べた変更として session-rename・session-start・session-archive と一覧の印が出るかを確かめる
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

if ! command -v daihon >/dev/null 2>&1; then
  if [ -x "${HOME}/Gekidan/.tools/bin/daihon" ]; then
    PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
  else
    echo "daihon が見つからないので実行できない" >&2
    exit 77
  fi
fi
command -v perl >/dev/null 2>&1 || { echo "perl が無いので実行できない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない" >&2; exit 77; }
[ -d "Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無いので実行できない" >&2; exit 77; }

ROOT="$(pwd)"
mkdir -p "${ROOT}/.tmp"
D="$(mktemp -d "${ROOT}/.tmp/try-view.XXXXXX")" || { echo "NG: 一時フォルダが作れない"; exit 1; }
LOG="$(mktemp "${ROOT}/.tmp/try-view-log.XXXXXX")" || { rm -rf "${D}"; echo "NG: 一時ファイルが作れない"; exit 1; }
trap 'rm -rf "${D}" "${LOG}"' EXIT

# git の名義が無い環境でも commit できるようにする（あるときはそのまま）
if [ -z "$(git config user.email 2>/dev/null)" ]; then
  export GIT_AUTHOR_NAME="kantoku-verify" GIT_AUTHOR_EMAIL="verify@example.invalid"
  export GIT_COMMITTER_NAME="kantoku-verify" GIT_COMMITTER_EMAIL="verify@example.invalid"
fi

# 下ごしらえ（s1-c1）
(
  cp -R "${ROOT}/Daihon/examples/v2/." "${D}" && cd "${D}" && git init -q && git add -A && git commit -qm base \
    && daihon view --out view.html && sed -e 's/<[^>]*>/ /g' view.html > view.txt
) > "${LOG}" 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  cat "${LOG}" 2>/dev/null
  echo "NG: 下ごしらえ（s1-c1）のコマンドが終了コード ${code} で終わった"
  exit 1
fi

# 下ごしらえ（s2-c1 の操作。台本の定義どおり。commit しない）
(
  cd "${D}" && sleep 3 && perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md && perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md && perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md && daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' && daihon view --out view.html --visit-gap 2s && sed -e 's/<[^>]*>/ /g' view.html > view.txt
) > "${LOG}" 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  cat "${LOG}" 2>/dev/null
  echo "NG: 下ごしらえ（s2-c1 の操作）のコマンドが終了コード ${code} で終わった"
  exit 1
fi

# 下ごしらえ（s2-c3 の操作。間をあけずに開き直す）
(
  cd "${D}" && daihon view --out view2.html --visit-gap 2s && sed -e 's/<[^>]*>/ /g' view2.html > view2.txt
) > "${LOG}" 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  cat "${LOG}" 2>/dev/null
  echo "NG: 下ごしらえ（s2-c3 の操作）のコマンドが終了コード ${code} で終わった"
  exit 1
fi

# s2-c2 の操作（台本の定義どおり）
(
  cd "${D}" && sleep 3 && daihon view --out view3.html --visit-gap 2s && daihon view --since HEAD --out since.html && sed -e 's/<[^>]*>/ /g' view3.html > view3.txt && sed -e 's/<[^>]*>/ /g' since.html > since.txt
) > "${LOG}" 2>&1
code=$?
cat "${LOG}" 2>/dev/null
if [ "${code}" -ne 0 ]; then
  echo "NG: s2-c2 の操作が終了コード ${code} で終わった"
  exit 1
fi
[ -s "${D}/view3.txt" ] || { echo "NG: view3.txt ができていない"; exit 1; }
[ -s "${D}/since.txt" ] || { echo "NG: since.txt ができていない"; exit 1; }

cat > "${D}/check.pl" <<'PERL'
use strict;
use warnings;
use utf8;
binmode STDOUT, ':encoding(UTF-8)';

my ($view3_path, $since_path) = @ARGV;
sub slurp { my $f = shift; open my $fh, '<:encoding(UTF-8)', $f or return undef; local $/; my $s = <$fh>; close $fh; return $s; }
sub nows { my $s = shift; $s =~ s/\s+//g; return $s; }
sub lines_of {
  my $t = shift;
  return grep { $_ ne '' } map { my $l = $_; $l =~ s/\s+/ /g; $l =~ s/^ | $//g; $l } split /\n/, $t;
}

# シナリオの ID と説明（空白は除いて比べる）
my %desc = (
  'session-start'      => '作業セッションを作り、一覧で名前を確かめる',
  'session-handoff'    => '別のマシン向けにセッションを引き継ぎ、そのマシンで続きから再開する',
  'session-archive'    => '終わったセッションを片づける',
  'done-notify'        => '長い作業が終わったら、デスクトップの通知で知る',
  'hotkey-resume'      => 'キーボードショートカット1つで、直前のセッションの状態を呼び出す',
  'session-rename'     => 'セッションの名前を後から変える',
  'cloud-sync'         => 'セッションをクラウドに同期して、どのマシンからでも開く',
  'session-share-link' => 'セッションを他の人にURLで共有する',
);
my @ids = sort keys %desc;
sub has_id { my ($l, $id) = @_; return $l =~ /(?<![\w-])\Q$id\E(?![\w-])/ ? 1 : 0; }

# 欄の範囲: 欄の名前で始まる行から、終わりの行（進み具合）の手前まで
sub section {
  my ($L, $title_re, $end_re) = @_;
  my ($s) = grep { nows($L->[$_]) =~ $title_re } 0 .. $#$L;
  return () unless defined $s;
  my $e = $#$L;
  for my $k ($s + 1 .. $#$L) { if (nows($L->[$k]) =~ $end_re) { $e = $k - 1; last; } }
  return ($s, $e);
}
# シナリオの一覧の範囲: 「シナリオ」の行から「ペルソナ」の行の手前まで（見送りの欄を含む）
sub list_range {
  my ($L, $after) = @_;
  my ($s) = grep { $_ > $after && nows($L->[$_]) eq 'シナリオ' } 0 .. $#$L;
  return () unless defined $s;
  my $e = $#$L;
  for my $k ($s + 1 .. $#$L) { if (nows($L->[$k]) eq 'ペルソナ') { $e = $k - 1; last; } }
  return ($s, $e);
}
# 一覧の 1 行ぶん: 説明の行から、ID の出る行まで（3 行以内）。依存待ちの文（「…」で始まる）は行ではない
sub row_windows {
  my ($L, $ls, $le, $id) = @_;
  my @w;
  my $d = nows($desc{$id});
  for my $i ($ls + 1 .. $le) {
    my $n = nows($L->[$i]);
    next if index($n, $d) < 0;
    next if $n =~ /^「/;
    my $end = $i;
    for my $j ($i .. ($i + 3 > $le ? $le : $i + 3)) { if (has_id($L->[$j], $id)) { $end = $j; last; } }
    my $win = join(' ', @{$L}[$i .. $end]);
    $win =~ s/理由[:：].*//;   # 見送りの理由の文は印ではない
    push @w, $win;
  }
  return @w;
}

my @ng;

# --- view3.txt ---
my $v3 = slurp($view3_path);
defined $v3 or do { print "NG: view3.txt が読めない\n"; exit 1; };
my @V = lines_of($v3);
my ($vs, $ve) = section(\@V, qr/^前回見たときからの変更/, qr/^進み具合$/);
if (!defined $vs) {
  push @ng, 'view3.txt に「前回見たときからの変更」の欄が無い';
} else {
  my $sec = join("\n", @V[$vs .. $ve]);
  my $secn = nows($sec);
  my @items = grep { has_id($sec, $_) || index($secn, nows($desc{$_})) >= 0 } @ids;
  push @ng, 'view3.txt の「前回見たときからの変更」に変更の項目（' . join('・', @items) . '）が出ている' if @items;
  push @ng, 'view3.txt の「前回見たときからの変更」に変更なしと出ていない' unless $secn =~ /変更なし/;
  my ($ls, $le) = list_range(\@V, $ve);
  if (!defined $ls) {
    push @ng, 'view3.txt にシナリオの一覧の欄が無い';
  } else {
    my @marked;
    for my $id (@ids) {
      for my $w (row_windows(\@V, $ls, $le, $id)) {
        my $rest = nows($w); my $d = nows($desc{$id}); $rest =~ s/\Q$d\E//;
        if ($rest =~ /(追加|変更|見送った)/) { push @marked, "${id}（「${1}」）"; last; }
      }
    }
    push @ng, 'view3.txt のシナリオの一覧に印の付いた行がある: ' . join('、', @marked) if @marked;
  }
}

# --- since.txt ---
my $st = slurp($since_path);
defined $st or do { print "NG: since.txt が読めない\n"; exit 1; };
my @S = lines_of($st);
my ($ss, $se) = section(\@S, qr/^HEADと比べた変更/, qr/^進み具合$/);
if (!defined $ss) {
  push @ng, 'since.txt に「HEAD と比べた変更」の欄が無い';
} else {
  for my $id ('session-rename', 'session-start', 'session-archive') {
    my $ok = 0;
    for my $i ($ss + 1 .. $se) { if (has_id($S[$i], $id)) { $ok = 1; last; } }
    push @ng, "since.txt の「HEAD と比べた変更」に ${id} が出ない" unless $ok;
  }
  my ($ls, $le) = list_range(\@S, $se);
  if (!defined $ls) {
    push @ng, 'since.txt にシナリオの一覧の欄が無い';
  } else {
    for my $m (['session-rename', '追加'], ['session-start', '変更']) {
      my ($id, $mark) = @$m;
      my $ok = 0;
      for my $w (row_windows(\@S, $ls, $le, $id)) {
        next unless has_id($w, $id);
        my $rest = nows($w); my $d = nows($desc{$id}); $rest =~ s/\Q$d\E//;
        if (index($rest, $mark) >= 0) { $ok = 1; last; }
      }
      push @ng, "since.txt のシナリオの一覧で ${id} の行に「${mark}」の印が付いていない" unless $ok;
    }
  }
}

if (@ng) { print "NG: $_\n" for @ng; exit 1; }
print "OK: view3.txt は変更なしで印の付いた行が無く、since.txt に HEAD と比べた 3 件と一覧の印が出る\n";
exit 0;
PERL

perl "${D}/check.pl" "${D}/view3.txt" "${D}/since.txt"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: view3.txt が変更なしで印の無い形になっていないか、since.txt に HEAD と比べた 3 件と一覧の印がそろっていない"
  exit 1
fi
exit 0
