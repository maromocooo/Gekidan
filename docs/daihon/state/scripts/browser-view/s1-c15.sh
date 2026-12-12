#!/usr/bin/env bash
# daihon-check: browser-view/s1-c15
# def-hash: sha256:1f9c05540c348e39a4d912b3dcb226a3fe8cc41cca90ac423b025e193c3f8f5a
# s1-c1 と同じ下ごしらえで書き出したページを sed で文字にし（view.txt）、
# 「あなたがやること」に、自動のチェック s2-c1 が落ちている session-handoff の人の確認
# （「ノート PC で pull してから sample-cli resume demo を実行する」もの＝s2-c2）が出ないことを確かめる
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

my @l;
for my $s (@raw) {
  chomp $s;
  $s =~ s/^\s+|\s+$//g;
  $s =~ s/\s+/ /g;
  push @l, $s if $s ne '';
}
# 空白とバッククォートを落として比べる
sub nz { my $s = shift; $s =~ s/[\s`]+//g; return $s; }

# ---- 「あなたがやること」の欄 ----
my $head = -1;
for my $i (0 .. $#l) { if (index($l[$i], 'あなたがやること') == 0) { $head = $i; last; } }
if ($head < 0) { print "NG: view.txt に「あなたがやること」の欄が無い\n"; exit 1; }

my $other = qr/^(前回見たときからの変更|前回からの変更|進み具合|シナリオ|ペルソナ|見送り \d+ 本)$/;
my $end = $#l;
for my $i ($head + 1 .. $#l) { if ($l[$i] =~ $other) { $end = $i - 1; last; } }
my @sec = @l[$head .. $end];

my $step  = nz('ノート PC で pull してから sample-cli resume demo を実行する');
my $title = nz('ノート PC で再開したとき、待たされずに元の状態が戻るか');
for my $s (@sec) {
  my $n = nz($s);
  if ($s =~ /(?<![\w-])session-handoff\s*·\s*s2-c2(?![\w-])/ || $s =~ /daihon\s+check\s+session-handoff\s+s2-c2(?![\w-])/) {
    print 'NG: 「あなたがやること」に session-handoff の人の確認 s2-c2 が出ている（' . $s . "）\n"; exit 1;
  }
  if (index($n, $step) >= 0) {
    print 'NG: 「あなたがやること」に「ノート PC で pull してから sample-cli resume demo を実行する」確認が出ている（' . $s . "）\n"; exit 1;
  }
  if (index($n, $title) >= 0) {
    print 'NG: 「あなたがやること」に session-handoff の人の確認の見出しが出ている（' . $s . "）\n"; exit 1;
  }
}

print "OK: 「あなたがやること」に session-handoff の人の確認（ノート PC で pull してから resume）が出ていない\n";
exit 0;
PERL

perl "${D}/check.pl" "${D}/view.txt"
exit $?
