#!/usr/bin/env bash
# daihon-check: browser-view/s1-c6
# def-hash: sha256:6703e01a663b5af0f78fc6c60a512b536aba7266196cb8a20b1907872cb8e158
# s1-c1 と同じ下ごしらえで書き出したページを sed で文字にし（view.txt）、
# 最初の欄が件数つきの「あなたがやること」で、承認（two-machine-dev）・
# 人の確認（done-notify。することと期待が分かれて出る）・
# 判断（先行調査 notify-permission が条件つき可、sakka consult --spike の打ち方つき）が出るかを確かめる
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

ROOT="$(pwd)"
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "NG: Daihon/examples/v2 が無い"; exit 1; }
mkdir -p "${ROOT}/.tmp"
D="$(mktemp -d "${ROOT}/.tmp/try-view.XXXXXX")" || { echo "NG: 一時フォルダが作れない"; exit 1; }
L="$(mktemp "${ROOT}/.tmp/try-view-log.XXXXXX")" || { rm -rf "${D}"; echo "NG: 一時ファイルが作れない"; exit 1; }
trap 'rm -rf "${D}" "${L}"' EXIT

# git の名義が無い環境でも commit できるようにする（あるときはそのまま）
if [ -z "$(git config user.email 2>/dev/null)" ]; then
  export GIT_AUTHOR_NAME="kantoku-verify" GIT_AUTHOR_EMAIL="verify@example.invalid"
  export GIT_COMMITTER_NAME="kantoku-verify" GIT_COMMITTER_EMAIL="verify@example.invalid"
fi

(
  cp -R "${ROOT}/Daihon/examples/v2/." "${D}" && cd "${D}" && git init -q && git add -A && git commit -qm base \
    && daihon view --out view.html && sed -e 's/<[^>]*>/ /g' view.html > view.txt
) > "${L}" 2>&1
code=$?
cat "${L}" 2>/dev/null
if [ "${code}" -ne 0 ]; then
  echo "NG: 下ごしらえのコマンドが終了コード ${code} で終わった（0 ではない）"
  exit 1
fi
[ -s "${D}/view.txt" ] || { echo "NG: view.txt が空か無い"; exit 1; }

cat > "${D}/check.pl" <<'PERL'
use strict;
use warnings;
use utf8;
binmode STDOUT, ':encoding(UTF-8)';

my ($path) = @ARGV;
open my $fh, '<:encoding(UTF-8)', $path or do { print "NG: view.txt が読めない\n"; exit 1; };
my @raw = <$fh>;
close $fh;

# 各行の前後の空白を落とし、空の行は捨てる
my @l;
for my $s (@raw) {
  chomp $s;
  $s =~ s/^\s+|\s+$//g;
  $s =~ s/\s+/ /g;
  push @l, $s if $s ne '';
}
sub nz { my $s = shift; $s =~ s/[\s`]+//g; return $s; }

my @ng;
sub ng { push @ng, $_[0]; }

# ---- 「あなたがやること」の見出し ----
my $head = -1;
for my $i (0 .. $#l) { if (index($l[$i], 'あなたがやること') == 0) { $head = $i; last; } }
if ($head < 0) { print "NG: view.txt に「あなたがやること」の欄が無い\n"; exit 1; }

# ほかの欄の見出し
my $other = qr/^(前回見たときからの変更|前回からの変更|進み具合|シナリオ|ペルソナ|見送り \d+ 本)$/;

# 最初の欄であること（ほかの欄の見出しがそれより前に無い）
for my $i (0 .. $head - 1) {
  if ($l[$i] =~ $other) { ng('「あなたがやること」より前にほかの欄「' . $l[$i] . '」がある'); last; }
}

# 件数つき
ng('「あなたがやること」に件数が付いていない（' . $l[$head] . '）')
  unless $l[$head] =~ /^あなたがやること\s*\d+\s*件/;

# 欄の範囲
my $end = $#l;
for my $i ($head + 1 .. $#l) { if ($l[$i] =~ $other) { $end = $i - 1; last; } }
my @sec = @l[$head + 1 .. $end];

# カードに分ける（種類の札「判断」「承認」「人の確認」で始まる行から次の札の手前まで）
my @cards;
for my $s (@sec) {
  if ($s =~ /^(判断|承認|人の確認)(\s|$)/) { push @cards, { kind => $1, lines => [$s] }; next; }
  push @{ $cards[-1]{lines} }, $s if @cards;
}

# 承認（two-machine-dev）
my @ap = grep { $_->{kind} eq '承認' && grep { /(?<![\w-])two-machine-dev(?![\w-])/ } @{ $_->{lines} } } @cards;
ng('「あなたがやること」に two-machine-dev の承認が出ていない') unless @ap;

# 人の確認（done-notify の「題名に demo、本文に「失敗」と終了コードが、読める大きさで出ている」が、することと期待に分かれて出る）
my $exp = nz('題名に demo、本文に「失敗」と終了コードが、読める大きさで出ている');
my $found_hc = 0;
my $why_hc = '「あなたがやること」に done-notify の人の確認「題名に demo、本文に「失敗」と終了コードが、読める大きさで出ている」が出ていない';
for my $c (grep { $_->{kind} eq '人の確認' } @cards) {
  my @ls = @{ $c->{lines} };
  my @e = grep { index(nz($_), $exp) >= 0 } @ls;
  next unless @e;
  unless (grep { /(?<![\w-])done-notify(?![\w-])/ } @ls) {
    $why_hc = '「題名に demo、本文に「失敗」と終了コードが…」の人の確認のカードに done-notify が出ていない';
    next;
  }
  my @exl = grep { /^期待[：:]/ && index(nz($_), $exp) >= 0 } @ls;
  my @dol = grep { /^すること[：:]/ && index(nz($_), $exp) < 0 } @ls;
  if (!@exl) { $why_hc = 'done-notify の人の確認で「題名に demo、本文に「失敗」と…」が期待として出ていない'; next; }
  if (!@dol) { $why_hc = 'done-notify の人の確認で、することが期待と分かれて出ていない'; next; }
  $found_hc = 1;
  last;
}
ng($why_hc) unless $found_hc;

# 判断（先行調査 notify-permission が条件つき可で、sakka consult --spike notify-permission の打ち方つき）
my $cmd = nz('sakka consult --spike notify-permission');
my $found_dc = 0;
my $why_dc = '「あなたがやること」に先行調査 notify-permission の判断が出ていない';
for my $c (grep { $_->{kind} eq '判断' } @cards) {
  my @ls = @{ $c->{lines} };
  my $all = join("\n", @ls);
  next unless $all =~ /(?<![\w-])notify-permission(?![\w-])/;
  unless (index($all, '先行調査') >= 0) { $why_dc = 'notify-permission の判断が先行調査として出ていない'; next; }
  unless (index($all, '条件つき可') >= 0) { $why_dc = '先行調査 notify-permission の判断に「条件つき可」が出ていない'; next; }
  unless (grep { index(nz($_), $cmd) >= 0 } @ls) { $why_dc = '先行調査 notify-permission の判断に sakka consult --spike notify-permission の打ち方が無い'; next; }
  $found_dc = 1;
  last;
}
ng($why_dc) unless $found_dc;

if (@ng) {
  print 'NG: ' . $ng[0] . "\n";
  print '  (' . $_ . ")\n" for @ng[1 .. $#ng];
  exit 1;
}
print "OK: 最初の欄が件数つきの「あなたがやること」で、承認・人の確認・判断が期待どおり出ている\n";
exit 0;
PERL

perl "${D}/check.pl" "${D}/view.txt"
exit $?
