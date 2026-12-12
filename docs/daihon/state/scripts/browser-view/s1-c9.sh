#!/usr/bin/env bash
# daihon-check: browser-view/s1-c9
# def-hash: sha256:b7477dafb571a5a101db729bfcfdbe285f8272ee8c5f46442485d0584e3a6aee
# 見本 Daihon/examples/v2 から書き出したページを文字にして、各シナリオの行が
# 「日本語の説明 → 優先度・ID・ペルソナ」の順で出ること、session-archive の待ちが
# 説明で書かれていること、hotkey-resume に先行調査の問いの結果待ちが出ることを確かめる。

set -u

for t in daihon git perl sed; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからないため、この環境では確かめられない" >&2
    exit 77
  fi
done

ROOT="$(pwd)"
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi

mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/try-view.XXXXXX")" || { echo "NG: 一時フォルダを作れない"; exit 1; }
trap 'rm -rf "${d}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2/." "${d}/" || { echo "NG: 見本を写せない"; exit 1; }
cd "${d}" || exit 1
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: 写した見本で git の commit ができない"; exit 1; }

if ! daihon view --out view.html > view-out.log 2>&1; then
  echo "NG: daihon view --out view.html が失敗した: $(tr '\n' ' ' < view-out.log)"
  exit 1
fi
sed -e 's/<[^>]*>/ /g' view.html > view.txt || { echo "NG: view.txt を作れない"; exit 1; }

cat > "${d}/check.pl" <<'PL'
use strict;
use warnings;
use utf8;
binmode STDOUT, ':encoding(UTF-8)';

my ($txtfile, $listfile) = @ARGV;

sub slurp {
  my ($f) = @_;
  open(my $fh, '<:encoding(UTF-8)', $f) or die "cannot open: " . $f;
  local $/;
  my $s = <$fh>;
  close $fh;
  return $s;
}

my $txt = slurp($txtfile);
$txt =~ s/&gt;/>/g;
$txt =~ s/&lt;/</g;
$txt =~ s/&amp;/&/g;
$txt =~ s/\s+/ /g;

# 台本の一覧から、行として出るはずのシナリオ（見送りを含む）を読む
my @rows;
for my $line (split /\n/, slurp($listfile)) {
  if ($line =~ /^- `([^`]+)`(?: \[(P\d)\])?((?: \@[\w-]+)*): (.+?)\s*$/) {
    my ($id, $pri, $ps, $desc) = ($1, $2, $3, $4);
    my @personas = grep { length } split / /, $ps;
    push @rows, { id => $id, pri => $pri, personas => \@personas, desc => $desc };
  }
}

my $ng = 0;
sub ng { print "NG: " . $_[0] . "\n"; $ng = 1; }

if (@rows < 7) {
  ng("台本の一覧からシナリオの行を読めない（" . scalar(@rows) . " 件）");
}
my ($sh) = grep { $_->{id} eq 'session-handoff' } @rows;
if (!$sh || ($sh->{pri} // '') ne 'P0' || join(' ', @{$sh->{personas}}) ne '@two-machine-dev') {
  ng("見本の session-handoff が P0・\@two-machine-dev になっていない");
}

# 説明のあとに、優先度・ID・ペルソナが添えられているか（説明の直後の短い範囲で見る）
my %after;   # id => 説明のあとの文字（待ちを読むのに使う）
for my $r (@rows) {
  my $desc = $r->{desc};
  my $ok = 0;
  my $pos = 0;
  while ((my $i = index($txt, $desc, $pos)) >= 0) {
    $pos = $i + 1;
    my $w = substr($txt, $i + length($desc), 80);
    next unless $w =~ /(?<![\w-])\Q$r->{id}\E(?![\w-])/;
    next if defined $r->{pri} && $w !~ /(?<!\S)\Q$r->{pri}\E(?!\w)/;
    my $all = 1;
    for my $p (@{$r->{personas}}) {
      $all = 0 unless $w =~ /(?<!\S)\Q$p\E(?![\w-])/;
    }
    next unless $all;
    $ok = 1;
    $after{$r->{id}} = substr($txt, $i + length($desc), 300);
    last;
  }
  if (!$ok) {
    my $want = join('・', grep { defined } ($r->{pri}, $r->{id}, @{$r->{personas}}));
    ng("行「" . $desc . "」のあとに " . $want . " が添えられていない（説明が先に出ていない）");
  }
}

# session-archive の待ちは、ID ではなく session-start の説明で書かれている
if (defined $after{'session-archive'}) {
  my $w = $after{'session-archive'};
  if ($w !~ /「作業セッションを作り、一覧で確かめる」が通るのを待っている/) {
    ng("session-archive の行に「作業セッションを作り、一覧で確かめる」が通るのを待っている、と出ない");
  }
  while ($w =~ /((?:\S+ ){0,2}\S*待っ)/g) {
    my $clause = $1;
    if ($clause =~ /session-start/) {
      ng("session-archive の行の待ちが ID の session-start で書かれている: " . $clause);
    }
  }
}

# hotkey-resume の行に、先行調査の問いの結果を待っていることが出る
if (defined $after{'hotkey-resume'}) {
  my $w = $after{'hotkey-resume'};
  my $q = '端末を前に出していなくても、常駐させた sample-cli のプロセスがグローバルなキーボードショートカットを受け取れるか？';
  if ($w !~ /先行調査.{0,5}\Q$q\E.{0,15}結果.{0,5}待/) {
    ng("hotkey-resume の行に、先行調査の問い「" . $q . "」の結果を待っていることが出ない");
  }
}

exit($ng ? 1 : 0);
PL

perl "${d}/check.pl" "${d}/view.txt" "${d}/daihon/scenarios.md"
rc=$?
if [ "${rc}" -ne 0 ]; then
  exit 1
fi
exit 0
