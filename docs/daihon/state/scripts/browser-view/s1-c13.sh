#!/usr/bin/env bash
# daihon-check: browser-view/s1-c13
# def-hash: sha256:348bae2846e34beb49f7e020b1b9217ea71b96c3e9635a986eee2a7eb52871d9
# s1-c1 と同じ下ごしらえで書き出したページを sed で文字にし（view.txt）、
# 「あなたがやること」に先行調査 global-hotkey の結果待ちの hotkey-resume の確認
# （実キーボードで ctrl+alt+r を押す／OS の確認で入力の監視を許可する）が 1 つも出ず、
# シナリオの一覧の hotkey-resume の行に先行調査の結果待ちであることが出るかを確かめる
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
# 空白とバッククォートを落として比べる
sub nz { my $s = shift; $s =~ s/[\s`]+//g; return $s; }

my @ng;
sub ng { push @ng, $_[0]; }

# ---- 「あなたがやること」の欄 ----
my $head = -1;
for my $i (0 .. $#l) { if (index($l[$i], 'あなたがやること') == 0) { $head = $i; last; } }
if ($head < 0) { print "NG: view.txt に「あなたがやること」の欄が無い\n"; exit 1; }

my $other = qr/^(前回見たときからの変更|前回からの変更|進み具合|シナリオ|ペルソナ|見送り \d+ 本)$/;
my $end = $#l;
for my $i ($head + 1 .. $#l) { if ($l[$i] =~ $other) { $end = $i - 1; last; } }
my @sec = @l[$head .. $end];

my $press = nz('実キーボードで ctrl+alt+r を押す');
my $allow = nz('OS の確認で入力の監視を許可する');
for my $s (@sec) {
  my $n = nz($s);
  # 確認のカードの ID の添え書き（hotkey-resume · s1-c1 など）か、記録のコマンド
  if ($s =~ /(?<![\w-])hotkey-resume\s*·\s*s\d+-c\d+/ || $s =~ /daihon\s+check\s+hotkey-resume(?![\w-])/) { ng('「あなたがやること」に hotkey-resume の確認が出ている（' . $s . '）'); last; }
  if (index($n, $press) >= 0) { ng('「あなたがやること」に「実キーボードで ctrl+alt+r を押す」確認が出ている（' . $s . '）'); last; }
  if (index($n, $allow) >= 0) { ng('「あなたがやること」に「OS の確認で入力の監視を許可する」確認が出ている（' . $s . '）'); last; }
}

# ---- シナリオの一覧の hotkey-resume の行 ----
my $list = -1;
for my $i ($end + 1 .. $#l) { if ($l[$i] eq 'シナリオ') { $list = $i; last; } }
if ($list < 0) {
  ng('view.txt にシナリオの一覧の欄が無い');
} else {
  # 行の頭（優先度・ID の添え書き）: 「P0〜P3 … ID …」の形の行
  my $rowre = qr/^P\d\s+[\w-]+\s+·/;
  my @starts = grep { $l[$_] =~ $rowre } ($list + 1 .. $#l);
  my @hk = grep { $l[$_] =~ /^P\d\s+hotkey-resume(?![\w-])/ } @starts;
  if (!@hk) {
    ng('シナリオの一覧に hotkey-resume の行が無い');
  } else {
    my $ok = 0;
    for my $s (@hk) {
      # 行の範囲: 説明の行（1 つ前）から、次の行の説明の手前・群の見出し・見送り・ペルソナの手前まで
      my $stop = $#l;
      for my $j ($s + 1 .. $#l) {
        if ($l[$j] =~ $rowre) { $stop = $j - 2; last; }
        if ($l[$j] =~ /^(手が要る|作業中|まだ確かめていない|詳細なし|通った) \d+$/ || $l[$j] =~ /^見送り \d+ 本$/ || $l[$j] eq 'ペルソナ') { $stop = $j - 1; last; }
      }
      for my $j ($s - 1 .. $stop) {
        next if $j < 0;
        if (index($l[$j], '先行調査') >= 0 && $l[$j] =~ /結果(を)?待/) { $ok = 1; last; }
      }
      last if $ok;
    }
    ng('シナリオの一覧の hotkey-resume の行に、先行調査の結果待ちであることが出ていない') unless $ok;
  }
}

if (@ng) {
  print 'NG: ' . $ng[0] . "\n";
  print '  (' . $_ . ")\n" for @ng[1 .. $#ng];
  exit 1;
}
print "OK: 「あなたがやること」に hotkey-resume の確認が出ず、一覧の hotkey-resume の行に先行調査の結果待ちが出ている\n";
exit 0;
PERL

perl "${D}/check.pl" "${D}/view.txt"
exit $?
