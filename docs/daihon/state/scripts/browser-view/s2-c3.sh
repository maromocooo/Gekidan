#!/usr/bin/env bash
# daihon-check: browser-view/s2-c3
# def-hash: sha256:68a3e376db80dc2a8141e80c487840dfb0b21b2135183fff9fa5c76dc6f17247
# s1-c1 の下ごしらえと s2-c1 の操作（commit しない変更 4 件と --visit-gap 2s の view）を踏んでから、
# 間をあけずに view2.html を作り直し、view2.txt にも s2-c1 と同じ 4 件と一覧の印（追加・変更）が出るかを確かめる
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
trap 'rm -rf "${D}" "${D}.log"' EXIT

# git の名義が無い環境でも commit できるようにする（あるときはそのまま）
if [ -z "$(git config user.email 2>/dev/null)" ]; then
  export GIT_AUTHOR_NAME="kantoku-verify" GIT_AUTHOR_EMAIL="verify@example.invalid"
  export GIT_COMMITTER_NAME="kantoku-verify" GIT_COMMITTER_EMAIL="verify@example.invalid"
fi

# 下ごしらえ（s1-c1）
(
  cp -R "${ROOT}/Daihon/examples/v2/." "${D}" && cd "${D}" && git init -q && git add -A && git commit -qm base \
    && daihon view --out view.html && sed -e 's/<[^>]*>/ /g' view.html > view.txt
) > "${D}.log" 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  cat "${D}.log" 2>/dev/null
  echo "NG: 下ごしらえ（s1-c1）のコマンドが終了コード ${code} で終わった"
  exit 1
fi

# 下ごしらえ（s2-c1 の操作。台本の定義どおり。commit しない）
(
  cd "${D}" && sleep 3 && perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md && perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md && perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md && daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' && daihon view --out view.html --visit-gap 2s && sed -e 's/<[^>]*>/ /g' view.html > view.txt
) > "${D}.log" 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  cat "${D}.log" 2>/dev/null
  echo "NG: 下ごしらえ（s2-c1 の操作）のコマンドが終了コード ${code} で終わった"
  exit 1
fi

# s2-c3 の操作（間をあけずに開き直す）
(
  cd "${D}" && daihon view --out view2.html --visit-gap 2s && sed -e 's/<[^>]*>/ /g' view2.html > view2.txt
) > "${D}.log" 2>&1
code=$?
cat "${D}.log" 2>/dev/null
if [ "${code}" -ne 0 ]; then
  echo "NG: s2-c3 の操作（daihon view --out view2.html --visit-gap 2s）が終了コード ${code} で終わった"
  exit 1
fi
[ -s "${D}/view2.txt" ] || { echo "NG: view2.txt ができていない"; exit 1; }

cat > "${D}/check.pl" <<'PERL'
use strict;
use warnings;
use utf8;
binmode STDOUT, ':encoding(UTF-8)';

my ($txt_path, $html_path) = @ARGV;
sub slurp { my $f = shift; open my $fh, '<:encoding(UTF-8)', $f or return undef; local $/; my $s = <$fh>; close $fh; return $s; }
my $txt = slurp($txt_path);
my $html = slurp($html_path);
defined $txt && defined $html or do { print "NG: view2.txt か view2.html が読めない\n"; exit 1; };

sub nows { my $s = shift; $s =~ s/\s+//g; return $s; }
my @L = grep { $_ ne '' } map { my $l = $_; $l =~ s/\s+/ /g; $l =~ s/^ | $//g; $l } split /\n/, $txt;

# 見出し（h1〜h3）の文字を集め、view2.txt の欄の区切りに使う
my %head;
while ($html =~ m{<h[1-3]\b[^>]*>(.*?)</h[1-3]\s*>}gis) {
  my $t = $1; $t =~ s/<[^>]*>/ /g; $t =~ s/&[a-z]+;|&#\d+;/ /g;
  my $k = nows($t); $head{$k} = 1 if $k ne '';
}
sub is_head { my $l = shift; return $head{ nows($l) } ? 1 : 0; }

my $TITLE = '前回見たときからの変更';
my ($cs) = grep { index($L[$_], $TITLE) == 0 } 0 .. $#L;
defined $cs or do { print "NG: view2.txt に「${TITLE}」の欄が無い\n"; exit 1; };
my $ce = $#L;
for my $k ($cs + 1 .. $#L) { if (is_head($L[$k])) { $ce = $k - 1; last; } }

my @ids = qw(session-rename session-start session-archive done-notify session-handoff hotkey-resume cloud-sync session-share-link);
sub has_other { my ($l, $self) = @_; for my $o (@ids) { next if $o eq $self; return 1 if $l =~ /(?<![\w-])\Q$o\E(?![\w-])/; } return 0; }

my @ng;
my @want = (
  [ 'session-rename',  [ qr/追加/ ], '足した session-rename（追加）' ],
  [ 'session-start',   [ qr/変更/ ], '変えた session-start（変更）' ],
  [ 'session-archive', [ qr/見送/, qr/片づけるほどセッションを溜める人がいない/ ], '見送った session-archive（理由「片づけるほどセッションを溜める人がいない」つき）' ],
  [ 'done-notify',     [ qr/s2-c2/, qr/落ち/, qr/本文の字が小さい/ ], '落ちた確認 done-notify の s2-c2（理由「本文の字が小さい」つき）' ],
);
for my $w (@want) {
  my ($id, $pats, $label) = @$w;
  my $ok = 0;
  for my $i ($cs + 1 .. $ce) {
    next unless $L[$i] =~ /(?<![\w-])\Q$id\E(?![\w-])/;
    my ($lo, $hi) = ($i, $i);
    $lo-- while $lo - 1 > $cs && $i - $lo < 2 && !has_other($L[$lo - 1], $id);
    $hi++ while $hi + 1 <= $ce && $hi - $i < 2 && !has_other($L[$hi + 1], $id);
    my $win = join(' ', @L[$lo .. $hi]);
    my $all = 1;
    for my $p (@$pats) { $all = 0 unless $win =~ $p; }
    if ($all) { $ok = 1; last; }
  }
  push @ng, "「${TITLE}」に $label が出ない" unless $ok;
}

# シナリオの一覧の印（「シナリオ」の欄の中で、説明の行から ID の行までに印がある）
my ($ls) = grep { $_ > $ce && nows($L[$_]) eq 'シナリオ' } 0 .. $#L;
if (!defined $ls) {
  push @ng, 'view2.txt にシナリオの一覧の欄が無い';
} else {
  my $le = $#L;
  for my $k ($ls + 1 .. $#L) { if (is_head($L[$k])) { $le = $k - 1; last; } }
  for my $m ([ 'session-rename', 'セッションの名前を後から変える', '追加' ],
             [ 'session-start',  '作業セッションを作り、一覧で名前を確かめる', '変更' ]) {
    my ($id, $desc, $mark) = @$m;
    my $ok = 0;
    for my $i ($ls + 1 .. $le) {
      next unless index($L[$i], $desc) >= 0;
      for my $j ($i .. ($i + 3 > $le ? $le : $i + 3)) {
        if ($L[$j] =~ /(?<![\w-])\Q$id\E(?![\w-])/) {
          my $win = join(' ', @L[$i .. $j]);
          $ok = 1 if index($win, $mark) >= 0;
          last;
        }
      }
      last if $ok;
    }
    push @ng, "シナリオの一覧で $id の行に「${mark}」の印が付いていない" unless $ok;
  }
}

if (@ng) { print "NG: $_\n" for @ng; exit 1; }
print "OK: 前回見たときからの変更に 4 件、一覧に追加・変更の印\n";
exit 0;
PERL

perl "${D}/check.pl" "${D}/view2.txt" "${D}/view2.html"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: 同じ回の中で開き直した view2.txt に、s2-c1 と同じ 4 件と一覧の印がそろっていない"
  exit 1
fi
exit 0
