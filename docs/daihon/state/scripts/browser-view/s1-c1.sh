#!/usr/bin/env bash
# daihon-check: browser-view/s1-c1
# def-hash: sha256:8eb3a0c1308f8dc2c714d6d7e4506922297c2ec426c8fb3f0a1df192ae61f977
#
# Daihon/examples/v2 を一時ディレクトリに写し、git に 1 回コミットしてから
# `daihon view --out view.html` と textutil で view.txt を作り、
#   - 終了コードが 0
#   - ペルソナの欄が 1 人 1 行（中身はその場に広げず）で、承認待ちの two-machine-dev が
#     「前回の承認から書き換わった」の印つきで承認済みの solo-dev より上に並び、行ごとに「読む」のボタンがある
#   - ペルソナの中身はページの中の <dialog> にあり、その中で人物像と「我慢できないこと」が先に出て、
#     目的・前提知識・環境・しないことは <details> の中にある
# を確かめる。終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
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

d="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c1.XXXXXX")" || exit 77
trap 'rm -rf "${d}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${d}/try-view" || { echo "FAIL: 見本の写しに失敗" >&2; exit 1; }
cd "${d}/try-view" || exit 1

export GIT_AUTHOR_NAME=kantoku GIT_AUTHOR_EMAIL=kantoku@example.invalid
export GIT_COMMITTER_NAME=kantoku GIT_COMMITTER_EMAIL=kantoku@example.invalid

git init -q && git add -A && git commit -qm base && daihon view --out view.html && textutil -convert txt -stdout view.html > view.txt
code=$?
if [ "${code}" -ne 0 ]; then
  echo "FAIL: コマンドの終了コードが ${code}" >&2
  exit 1
fi
[ -s view.html ] || { echo "FAIL: view.html が無い" >&2; exit 1; }

perl - view.html <<'PERL'
use strict;
use warnings;
use utf8;
binmode STDOUT, ':encoding(UTF-8)';
binmode STDERR, ':encoding(UTF-8)';

my $file = shift @ARGV;
open my $fh, '<:encoding(UTF-8)', $file or die "FAIL: view.html を開けない\n";
local $/;
my $html = <$fh>;
close $fh;

my @fails;
sub fail { push @fails, shift; }

my @personas = (
  {
    id => 'two-machine-dev', name => '2 台のマシンを行き来する人',
    top => '家の Linux のデスクトップと、持ち歩く macOS のノート PC を使い分けて開発している',
    hate => '引き継いだはずの作業が、もう片方のマシンで見つからないこと',
    folded => [
      ['目的', '片方のマシンで始めた作業を、もう片方のマシンで同じところから続けたい'],
      ['前提知識', 'SSH で別のマシンに入れる'],
      ['環境', 'Linux のデスクトップ（外付けキーボード）と macOS のノート PC'],
    ],
  },
  {
    id => 'solo-dev', name => 'ひとりで開発する人',
    top => 'ひとりで小さなプロダクトを開発している',
    hate => '何が起きたか分からないまま黙って終わるコマンド',
    folded => [
      ['目的', '作業の区切りごとに状態を残し、中断しても迷わずに続きへ戻りたい'],
      ['前提知識', 'シェルの基本操作、環境変数、終了コードは分かる'],
      ['環境', 'macOS のノート PC 1 台。内蔵キーボードを使う'],
      ['しないこと', '設定ファイルを手で書くこと'],
    ],
  },
);

# --- ページの中のモーダル（<dialog>） ---
my @dialogs = ($html =~ /(<dialog\b.*?<\/dialog>)/sg);
fail('ページに <dialog> が無い') unless @dialogs;

(my $nodialog = $html) =~ s/<dialog\b.*?<\/dialog>//sg;

# --- ペルソナの欄（<dialog> を除いた部分） ---
my $section;
if ($nodialog =~ /<h2\b[^>]*>(?:[^<]|<(?!\/h2)[^>]*>)*ペルソナ(?:[^<]|<(?!\/h2)[^>]*>)*<\/h2>(.*?)(?=<h2\b|<script\b|\z)/s) {
  $section = $1;
} else {
  fail('ペルソナの欄（見出し）が見つからない');
}

if (defined $section) {
  my $two_re  = qr/two-machine-dev|2 台のマシンを行き来する人/;
  my $solo_re = qr/solo-dev|ひとりで開発する人/;
  my ($p2, $ps) = (-1, -1);
  $p2 = $-[0] if $section =~ $two_re;
  $ps = $-[0] if $section =~ $solo_re;
  if ($p2 < 0) { fail('ペルソナの欄に two-machine-dev の行が無い'); }
  if ($ps < 0) { fail('ペルソナの欄に solo-dev の行が無い'); }
  if ($p2 >= 0 && $ps >= 0) {
    if ($p2 > $ps) {
      fail('承認待ちの two-machine-dev が承認済みの solo-dev より上に並んでいない');
    } else {
      my $row2 = substr($section, $p2, $ps - $p2);
      my $rows = substr($section, $ps);
      fail('two-machine-dev の行に「前回の承認から書き換わった」の印が無い')
        unless $row2 =~ /前回の承認から書き換わった/;
      fail('two-machine-dev の行に承認待ちの印が無い') unless $row2 =~ /承認待ち/;
      fail('solo-dev の行に承認済みの印が無い') unless $rows =~ /承認済み/;
      my $btn = qr/<button\b[^>]*>(?:[^<]|<(?!\/button)[^>]*>)*?読む/;
      fail('two-machine-dev の行に「読む」のボタンが無い') unless $row2 =~ $btn;
      fail('solo-dev の行に「読む」のボタンが無い') unless $rows =~ $btn;
    }
  }
  # 1 人 1 行: 中身（人物像・我慢できないこと・目的など）は欄に広げず、モーダルに入れる
  for my $p (@personas) {
    for my $t ($p->{top}, $p->{hate}, map { $_->[1] } @{ $p->{folded} }) {
      if (index($section, $t) >= 0) {
        fail($p->{id} . ' の中身がペルソナの欄にそのまま広がっている（1 人 1 行でない）: ' . $t);
        last;
      }
    }
  }
}

# --- モーダルの中身 ---
for my $p (@personas) {
  my ($dlg) = grep { index($_, $p->{top}) >= 0 } @dialogs;
  unless (defined $dlg) {
    fail($p->{id} . ' の人物像が <dialog> の中に無い');
    next;
  }
  my @details;
  while ($dlg =~ /(<details\b.*?<\/details>)/sg) {
    push @details, [$-[0], $1];
  }
  (my $open = $dlg) =~ s/<details\b.*?<\/details>//sg;
  fail($p->{id} . ' の人物像が <dialog> の中で <details> の外に出ていない') unless index($open, $p->{top}) >= 0;
  fail($p->{id} . ' の「我慢できないこと」が <dialog> の中で <details> の外に出ていない')
    unless index($dlg, $p->{hate}) >= 0 && index($open, $p->{hate}) >= 0 && $open =~ /我慢できないこと/;

  my $top_pos  = index($dlg, $p->{top});
  my $hate_pos = index($dlg, $p->{hate});
  for my $f (@{ $p->{folded} }) {
    my ($label, $text) = @$f;
    my ($hit) = grep { index($_->[1], $text) >= 0 } @details;
    unless (defined $hit) {
      fail($p->{id} . ' の ' . $label . ' が <dialog> の中の <details> に入っていない');
      next;
    }
    fail($p->{id} . ' の ' . $label . ' の見出しが <details> の中に無い') unless $hit->[1] =~ /\Q$label\E/;
    fail($p->{id} . ' の ' . $label . ' が <details> の外にも出ている') if index($open, $text) >= 0;
    fail($p->{id} . ' の人物像と「我慢できないこと」が ' . $label . ' より先に出ていない')
      unless $top_pos >= 0 && $hate_pos >= 0 && $top_pos < $hit->[0] && $hate_pos < $hit->[0];
  }
}

if (@fails) {
  print STDERR "FAIL: $_\n" for @fails;
  exit 1;
}
print "OK: ペルソナの欄は 1 人 1 行で、two-machine-dev（印つき）が solo-dev より上、行ごとに「読む」、中身は <dialog> の中で人物像と我慢できないことが先、残りは <details> の中\n";
exit 0;
PERL
rc=$?
exit "${rc}"
