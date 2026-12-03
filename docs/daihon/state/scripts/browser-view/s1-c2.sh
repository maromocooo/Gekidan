#!/usr/bin/env bash
# daihon-check: browser-view/s1-c2
# def-hash: sha256:a5323c7dbd223418566687b9cb69cb964bc72a24496164ba9052054e6c200550
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから view.txt を読む。
#   - 進み具合に「通った 0・作業中 2・手が要る 1・まだ確かめていない 1・詳細なし 1」と見送り 2 本の数が出る
#   - シナリオが「手が要る」（done-notify）→「作業中」（session-start・session-handoff）→
#     「まだ確かめていない」（hotkey-resume）→「詳細なし」（session-archive）の順に分かれて並ぶ
#   - 見送りの cloud-sync と session-share-link が理由つきで別に（「見送り」の見出しの下に）出る
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for cmd in git textutil daihon perl; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "SKIP: ${cmd} が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi

d="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c2.XXXXXX")" || exit 77
trap 'rm -rf "${d}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${d}/try-view" || { echo "FAIL: 見本の写しに失敗" >&2; exit 1; }
cd "${d}/try-view" || exit 1

export GIT_AUTHOR_NAME=kantoku GIT_AUTHOR_EMAIL=kantoku@example.invalid
export GIT_COMMITTER_NAME=kantoku GIT_COMMITTER_EMAIL=kantoku@example.invalid

git init -q && git add -A && git commit -qm base && daihon view --out view.html && textutil -convert txt -stdout view.html > view.txt
code=$?
if [ "${code}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（daihon view --out view.html と textutil）の終了コードが ${code}" >&2
  exit 1
fi
[ -s view.txt ] || { echo "FAIL: view.txt が空か無い" >&2; exit 1; }

perl - view.txt <<'PERL'
use strict;
use warnings;
use utf8;
binmode STDOUT, ':encoding(UTF-8)';
binmode STDERR, ':encoding(UTF-8)';

my $file = shift @ARGV;
open my $fh, '<:encoding(UTF-8)', $file or die "FAIL: view.txt を開けない\n";
local $/;
my $txt = <$fh>;
close $fh;

my @raw = split /\n/, $txt;
# 空白の出かたに左右されないよう、行ごとに空白をすべて除き、全角の括弧は半角に寄せて比べる
my @l = map { (my $n = $_) =~ s/\s+//g; $n =~ tr/（）/()/; $n } @raw;

my @fails;
sub fail { push @fails, shift; }
sub find_line {
  my ($re, $from, $to) = @_;
  $to = $#l unless defined $to;
  for my $i ($from .. $to) { return $i if $l[$i] =~ $re; }
  return -1;
}

# ---- 進み具合 ----
my $pg = find_line(qr/^進み具合$/, 0);
if ($pg < 0) { print STDERR "FAIL: view.txt に「進み具合」の欄が無い\n"; exit 1; }
my $sc = find_line(qr/^シナリオ$/, $pg + 1);
if ($sc < 0) { print STDERR "FAIL: 「進み具合」のあとに「シナリオ」の欄が無い\n"; exit 1; }
my $prog = join("\n", @l[$pg .. $sc - 1]);

my @counts = (
  ['通った', 0], ['作業中', 2], ['手が要る', 1], ['まだ確かめていない', 1], ['詳細なし', 1],
);
for my $c (@counts) {
  my ($label, $n) = @$c;
  if ($prog =~ /(?<!\p{L})\Q$label\E(\d+)(?!\d)/) {
    if ($1 == $n) { print 'OK: 進み具合に「' . $label . ' ' . $n . "」\n"; }
    else { fail('進み具合の「' . $label . '」が ' . $1 . '（期待は ' . $n . '）'); }
  } else {
    fail('進み具合に「' . $label . '」の数が無い');
  }
}
if ($prog =~ /(?<!\p{L})見送り(\d+)本?/) {
  if ($1 == 2) { print "OK: 進み具合に見送り 2 本\n"; }
  else { fail('進み具合の見送りが ' . $1 . ' 本（期待は 2 本）'); }
} else {
  fail('進み具合に見送りの数が無い');
}

# ---- シナリオの欄: 状態ごとの見出し（数つき）と、各シナリオの入る見出し ----
my $end = find_line(qr/^ペルソナ$/, $sc + 1);
$end = $#l + 1 if $end < 0;
my @labels = ('手が要る', '作業中', 'まだ確かめていない', '詳細なし', '通った', '見送り');
my %head;
my @heads;
for my $i ($sc + 1 .. $end - 1) {
  for my $lab (@labels) {
    if ($l[$i] =~ /^\Q$lab\E\d+本?$/) {
      unless (exists $head{$lab}) { $head{$lab} = $i; push @heads, [$i, $lab]; }
      last;
    }
  }
}
my @need = ('手が要る', '作業中', 'まだ確かめていない', '詳細なし', '見送り');
my $missing = 0;
for my $h (@need) {
  unless (exists $head{$h}) { fail('シナリオの欄に「' . $h . '」の見出しが無い'); $missing = 1; }
}

unless ($missing) {
  if ($head{'手が要る'} < $head{'作業中'} && $head{'作業中'} < $head{'まだ確かめていない'}
      && $head{'まだ確かめていない'} < $head{'詳細なし'}) {
    print "OK: シナリオが「手が要る」→「作業中」→「まだ確かめていない」→「詳細なし」の順に分かれて並ぶ\n";
  } else {
    fail('シナリオの見出しが「手が要る」→「作業中」→「まだ確かめていない」→「詳細なし」の順になっていない');
  }

  my $under = sub {
    my ($i) = @_;
    my $n = '';
    for my $h (@heads) { $n = $h->[1] if $h->[0] < $i; }
    return $n;
  };
  my $idline = sub {
    my ($id, $from) = @_;
    for my $i ($from .. $end - 1) {
      return $i if $raw[$i] =~ /(?<![A-Za-z0-9-])\Q$id\E(?![A-Za-z0-9-])/;
    }
    return -1;
  };
  my @ids = ('done-notify', 'session-start', 'session-handoff', 'hotkey-resume', 'session-archive');
  # 行の範囲（その行の id から、次の行の id か次の見出しまで）
  my %pos;
  for my $id (@ids) { $pos{$id} = $idline->($id, $sc + 1); }
  my $row = sub {
    my ($id) = @_;
    my $s = $pos{$id};
    my $e = $end;
    for my $o (@ids) { $e = $pos{$o} if $pos{$o} > $s && $pos{$o} < $e; }
    for my $h (@heads) { $e = $h->[0] if $h->[0] > $s && $h->[0] < $e; }
    my $lo = $s - 2 > $sc ? $s - 2 : $sc + 1;
    return join("\n", @l[$lo .. $e - 1]);
  };

  my @want = (
    ['done-notify', '手が要る'],
    ['session-start', '作業中'], ['session-handoff', '作業中'],
    ['hotkey-resume', 'まだ確かめていない'],
    ['session-archive', '詳細なし'],
  );
  for my $w (@want) {
    my ($id, $g) = @$w;
    my $i = $pos{$id};
    if ($i < 0) { fail('シナリオの欄に ' . $id . ' が無い'); next; }
    my $u = $under->($i);
    if ($u eq $g) { print 'OK: ' . $id . ' は「' . $g . "」の下\n"; }
    else { fail($id . ' が「' . $g . '」ではなく「' . ($u eq '' ? '見出しの外' : $u) . '」の下に出る'); }
  }
  if ($pos{'done-notify'} >= 0) {
    if ($row->('done-notify') =~ /人の確認待ち/) { print "OK: done-notify は人の確認待ち\n"; }
    else { fail('done-notify の行に人の確認待ちであることが出ていない'); }
  }
  if ($pos{'session-handoff'} >= 0) {
    if ($row->('session-handoff') =~ /落ち/) { print "OK: session-handoff は自動のチェックが落ちている\n"; }
    else { fail('session-handoff の行に自動のチェックが落ちていることが出ていない'); }
  }

  # ---- 見送り: 「見送り」の見出しの下に id と理由 ----
  my @declined = (
    ['cloud-sync',
     'アカウントの登録と外部サービスへの送信が要り、spec.mdの制約に反する。2台のあいだはsession-handoffで足りる'],
    ['session-share-link',
     'どのペルソナも他の人と作業を分けない。使う人が出てきたらペルソナから足す'],
  );
  my $dh = $head{'見送り'};
  for my $dc (@declined) {
    my ($id, $reason) = @$dc;
    my $i = $idline->($id, $dh + 1);
    if ($i < 0) { fail('「見送り」の見出しの下に ' . $id . ' が無い'); next; }
    my $u = $under->($i);
    if ($u ne '見送り') { fail($id . ' が「見送り」ではなく「' . $u . '」の下に出る'); next; }
    my $lo = $i - 3 > $dh ? $i - 3 : $dh + 1;
    my $hi = $i + 4 < $end - 1 ? $i + 4 : $end - 1;
    my $win = join('', @l[$lo .. $hi]);
    if (index($win, $reason) >= 0) { print 'OK: 見送りの ' . $id . " が理由つきで出る\n"; }
    else { fail('見送りの ' . $id . ' の理由が見つからない'); }
  }
}

if (@fails) {
  print STDERR 'FAIL: ' . $_ . "\n" for @fails;
  exit 1;
}
print "OK: 進み具合の数と見送り 2 本が出て、シナリオが手が要る→作業中→まだ確かめていない→詳細なしの順に分かれ、見送りの 2 本が理由つきで別に出る\n";
exit 0;
PERL
rc=$?
exit "${rc}"
