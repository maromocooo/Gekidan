#!/usr/bin/env bash
# daihon-check: browser-view/s1-c10
# def-hash: sha256:c0c92f89c3fecc7d7d5779e15bd9df0137c11f122a58172eaa3aaf4117d5717d
# s1-c1 と同じ下ごしらえで書き出したページを sed で文字にし（view.txt）、session-handoff の行の中身に
#   要件 r1〜r3 の文、s2-c1 が「落ちた」で強いモデル（claude）が付けたことと理由、
#   s1-c2 が「通った」でスクリプトの再実行で確かめたこと、s2-c2 が人の確認がまだであること
# が出ることを確かめる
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
[ -f "${D}/daihon/scenarios/session-handoff.md" ] || { echo "NG: 見本に daihon/scenarios/session-handoff.md が無い"; exit 1; }

cat > "${D}/check.pl" <<'PERL'
use strict;
use warnings;
use utf8;
binmode STDOUT, ':encoding(UTF-8)';

my ($txt, $detail) = @ARGV;
sub slurp {
  my $p = shift;
  open my $fh, '<:encoding(UTF-8)', $p or do { print "NG: $p が読めない\n"; exit 1; };
  local $/; my $s = <$fh>; close $fh; return $s;
}
sub unent { my $s = shift; $s =~ s/&gt;/>/g; $s =~ s/&lt;/</g; $s =~ s/&quot;/"/g; $s =~ s/&#39;/'/g; $s =~ s/&amp;/&/g; return $s; }
# 空白とバッククォートを落として比べる
sub nz { my $s = shift; $s =~ s/[\s`]+//g; return $s; }

# ---- 見本の詳細から要件 r1〜r3 の文を取る ----
my %req; my $in = 0;
for my $line (split /\n/, slurp($detail)) {
  if ($line =~ /^##\s/) { $in = ($line =~ /^##\s*要件/) ? 1 : 0; next; }
  next unless $in;
  $req{$1} = $2 if $line =~ /^-\s+(r\d+):\s*(.+?)\s*$/;
}
for my $r (qw(r1 r2 r3)) {
  if (!defined $req{$r}) { print "NG: 見本の session-handoff.md の要件に $r が無い\n"; exit 1; }
}

my @l;
for my $s (split /\n/, slurp($txt)) {
  $s = unent($s);
  $s =~ s/^\s+|\s+$//g;
  $s =~ s/\s+/ /g;
  push @l, $s if $s ne '';
}

# ---- session-handoff の行: 添え書き（優先度・ID）の行から、次のシナリオの添え書きの行の手前まで ----
my $meta = qr/^P\d\s+([a-z0-9][a-z0-9-]*)\s*·/;
my $st = -1;
for my $i (0 .. $#l) { if ($l[$i] =~ $meta && $1 eq 'session-handoff') { $st = $i; last; } }
if ($st < 0) { print "NG: view.txt に session-handoff の行（優先度と ID の添え書き）が無い\n"; exit 1; }
my $en = $#l;
for my $i ($st + 1 .. $#l) { if ($l[$i] =~ $meta && $1 ne 'session-handoff') { $en = $i - 1; last; } }
my @blk = @l[$st .. $en];
my $all = nz(join("\n", @blk));

my @ng;
for my $r (qw(r1 r2 r3)) {
  push @ng, "session-handoff の行の中身に要件 $r の文「$req{$r}」が無い" if index($all, nz($req{$r})) < 0;
}

# チェックの ID を含む行（1 つの確認が 1 行に並ぶ）のうち、条件を満たすものがあるか
sub lines_of { my $id = shift; return grep { /(?<![\w-])\Q$id\E(?![\w-])/ } @blk; }

my @c1 = lines_of('s2-c1');
my $why = nz('実機の 2 台では SAMPLE_CLI_HOME がホームの下にあり、push しても引き継ぎの記録がもう 1 台に届かない');
if (!@c1) { push @ng, 'session-handoff の行の中身に s2-c1 が無い'; }
else {
  push @ng, 's2-c1 が「落ちた」と出ていない' unless grep { index($_, '落ちた') >= 0 } @c1;
  push @ng, 's2-c1 を強いモデル（claude）が付けたことが出ていない'
    unless grep { index($_, '強いモデル') >= 0 && /(?<![\w-])claude(?![\w-])/ } @c1;
  push @ng, 's2-c1 の理由「実機の 2 台では SAMPLE_CLI_HOME がホームの下にあり、push しても引き継ぎの記録がもう 1 台に届かない」が出ていない'
    unless grep { index(nz($_), $why) >= 0 } @c1;
}

my @c2 = lines_of('s1-c2');
if (!@c2) { push @ng, 'session-handoff の行の中身に s1-c2 が無い'; }
else {
  push @ng, 's1-c2 が「通った」と出ていない' unless grep { index($_, '通った') >= 0 } @c2;
  push @ng, 's1-c2 をスクリプトの再実行で確かめたことが出ていない'
    unless grep { index(nz($_), 'スクリプトの再実行') >= 0 } @c2;
}

my @c3 = lines_of('s2-c2');
if (!@c3) { push @ng, 'session-handoff の行の中身に s2-c2 が無い'; }
else {
  push @ng, 's2-c2 が人の確認がまだであると出ていない'
    unless grep { index(nz($_), '人の確認がまだ') >= 0 || (index($_, '人の確認') >= 0 && index($_, 'まだ') >= 0) } @c3;
}

if (@ng) {
  print 'NG: ' . join(' / ', @ng) . "\n";
  exit 1;
}
print "OK: session-handoff の行の中身に要件 r1〜r3 の文と、s2-c1（落ちた・強いモデル claude・理由）、s1-c2（通った・スクリプトの再実行）、s2-c2（人の確認がまだ）が出ている\n";
exit 0;
PERL

perl "${D}/check.pl" "${D}/view.txt" "${D}/daihon/scenarios/session-handoff.md"
exit $?
