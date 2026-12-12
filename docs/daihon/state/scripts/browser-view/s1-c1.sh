#!/usr/bin/env bash
# daihon-check: browser-view/s1-c1
# def-hash: sha256:f71e5ad70bafb1b227c6aa0b0f5f11b781f7b59e963441ffd540e628c9f5531d
# 書き出したページ（daihon view --out）のペルソナの欄とモーダルを確かめる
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
mkdir -p "${ROOT}/.tmp"
D="$(mktemp -d "${ROOT}/.tmp/try-view.XXXXXX")" || { echo "NG: 一時フォルダが作れない"; exit 1; }
trap 'rm -rf "${D}" "${D}.log"' EXIT

# git の名義が無い環境でも commit できるようにする（あるときはそのまま）
if [ -z "$(git config user.email 2>/dev/null)" ]; then
  export GIT_AUTHOR_NAME="kantoku-verify" GIT_AUTHOR_EMAIL="verify@example.invalid"
  export GIT_COMMITTER_NAME="kantoku-verify" GIT_COMMITTER_EMAIL="verify@example.invalid"
fi

(
  cp -R "${ROOT}/Daihon/examples/v2/." "${D}" && cd "${D}" && git init -q && git add -A && git commit -qm base \
    && daihon view --out view.html && sed -e 's/<[^>]*>/ /g' view.html > view.txt
) > "${D}.log" 2>&1
code=$?
cat "${D}.log" 2>/dev/null
rm -f "${D}.log"
if [ "${code}" -ne 0 ]; then
  echo "NG: 手順のコマンドが終了コード ${code} で終わった（0 ではない）"
  exit 1
fi
[ -s "${D}/view.html" ] || { echo "NG: view.html が書き出されていない"; exit 1; }

cat > "${D}/check.pl" <<'PERL'
use strict;
use warnings;

my ($html_path, $pdir) = @ARGV;
local $/;
open my $fh, '<', $html_path or do { print "NG: view.html が読めない\n"; exit 1; };
my $html = <$fh>;
close $fh;

my @ng;
sub ng { push @ng, $_[0]; }
sub strip { my $s = shift; $s =~ s/<[^>]*>/ /g; $s =~ s/\s+/ /g; return $s; }
sub norm { my $s = shift; $s =~ s/`//g; $s =~ s/\s+/ /g; $s =~ s/^\s+|\s+$//g; return $s; }

# ペルソナの md から、見出しごとの最初の 1 行を読む
sub persona_sections {
  my $path = shift;
  open my $p, '<', $path or return {};
  my $t = <$p>;
  close $p;
  my %sec;
  my $cur;
  for my $line (split /\n/, $t) {
    if ($line =~ /^##\s+(.+?)\s*$/) { $cur = $1; next; }
    next unless defined $cur;
    next if exists $sec{$cur};
    my $l = $line;
    $l =~ s/^\s*-\s+//;
    next if $l =~ /^\s*$/;
    $sec{$cur} = norm($l);
  }
  return \%sec;
}

# ---- ペルソナの欄（見出しにペルソナとある h2 から、次の h2 / dialog / script まで）----
my $sec;
my $h2_re = qr/<h2[^>]*>\s*\xe3\x83\x9a\xe3\x83\xab\xe3\x82\xbd\xe3\x83\x8a[^<]*<\/h2>/; # 「ペルソナ」
if ($html =~ /$h2_re(.*?)(?=<h2|<dialog|<script|\z)/s) {
  $sec = $1;
} else {
  ng("ペルソナの欄（見出し「ペルソナ」）が見つからない");
}

my $btn_re = qr/<button[^>]*>\s*\xe8\xaa\xad\xe3\x82\x80\s*<\/button>/; # 「読む」
if (defined $sec) {
  # 「読む」のボタンで区切って 1 行ずつにする（ボタンはその行に含める）
  my @rows;
  my $s = $sec;
  while ($s =~ /\G(.*?$btn_re)/gcs) { push @rows, $1; }
  my %idx;
  for my $id ('two-machine-dev', 'solo-dev') {
    my @hit = grep { $rows[$_] =~ /(?<![\w-])\Q$id\E(?![\w-])/ } 0 .. $#rows;
    if (@hit == 0) {
      if ($sec =~ /(?<![\w-])\Q$id\E(?![\w-])/) {
        ng("ペルソナの欄の " . $id . " の行に「読む」のボタンが無い");
      } else {
        ng("ペルソナの欄に " . $id . " の行が無い");
      }
    } elsif (@hit > 1) {
      ng("ペルソナの欄で " . $id . " が 1 行にまとまっていない（" . scalar(@hit) . " 行に出る）");
    } else {
      $idx{$id} = $hit[0];
    }
  }
  # 1 行に 2 人入っていないこと（1 人 1 行）
  for my $i (0 .. $#rows) {
    my $n = 0;
    for my $id ('two-machine-dev', 'solo-dev') { $n++ if $rows[$i] =~ /(?<![\w-])\Q$id\E(?![\w-])/; }
    ng("ペルソナの欄で 1 つの行に 2 人が入っている") if $n > 1;
  }
  if (defined $idx{'two-machine-dev'} && defined $idx{'solo-dev'}) {
    my $t = strip($rows[$idx{'two-machine-dev'}]);
    my $o = strip($rows[$idx{'solo-dev'}]);
    ng("two-machine-dev の行に「承認待ち」の印が無い") unless $t =~ /\xe6\x89\xbf\xe8\xaa\x8d\xe5\xbe\x85\xe3\x81\xa1/; # 承認待ち
    ng("two-machine-dev の行に「前回の承認から書き換わった」の印が無い")
      unless $t =~ /\xe5\x89\x8d\xe5\x9b\x9e\xe3\x81\xae\xe6\x89\xbf\xe8\xaa\x8d\xe3\x81\x8b\xe3\x82\x89\xe6\x9b\xb8\xe3\x81\x8d\xe6\x8f\x9b\xe3\x82\x8f\xe3\x81\xa3\xe3\x81\x9f/; # 前回の承認から書き換わった
    ng("solo-dev の行が承認済みと出ていない") unless $o =~ /\xe6\x89\xbf\xe8\xaa\x8d\xe6\xb8\x88\xe3\x81\xbf/; # 承認済み
    ng("承認待ちの two-machine-dev が承認済みの solo-dev より上に並んでいない")
      unless $idx{'two-machine-dev'} < $idx{'solo-dev'};
  }
}

# ---- モーダル（<dialog>）----
my $hate_label = "\xe6\x88\x91\xe6\x85\xa2\xe3\x81\xa7\xe3\x81\x8d\xe3\x81\xaa\xe3\x81\x84\xe3\x81\x93\xe3\x81\xa8"; # 我慢できないこと
my $person_label = "\xe4\xba\xba\xe7\x89\xa9\xe5\x83\x8f"; # 人物像
my @later = (
  "\xe7\x9b\xae\xe7\x9a\x84",                         # 目的
  "\xe5\x89\x8d\xe6\x8f\x90\xe7\x9f\xa5\xe8\xad\x98", # 前提知識
  "\xe7\x92\xb0\xe5\xa2\x83",                         # 環境
  "\xe3\x81\x97\xe3\x81\xaa\xe3\x81\x84\xe3\x81\x93\xe3\x81\xa8", # しないこと
);
my @dialogs = ($html =~ /(<dialog\b.*?<\/dialog>)/gs);
ng("ページの中にモーダル（<dialog>）が無い") unless @dialogs;

for my $id ('two-machine-dev', 'solo-dev') {
  my @d = grep { /(?<![\w-])\Q$id\E(?![\w-])/ } @dialogs;
  if (!@d) { ng($id . " の中身を入れたモーダル（<dialog>）が無い"); next; }
  my $dlg = $d[0];
  my $sections = persona_sections($pdir . '/' . $id . '.md');
  my $dpos = index($dlg, '<details');
  if ($dpos < 0) { ng($id . " のモーダルに開いて読む形（<details>）が無い"); next; }
  my $before = strip(substr($dlg, 0, $dpos));
  my @det = ($dlg =~ /(<details\b.*?<\/details>)/gs);
  my $inside = strip(join(' ', @det));
  my $outside_html = $dlg;
  $outside_html =~ s/<details\b.*?<\/details>//gs;
  my $outside = strip($outside_html);

  ng($id . " のモーダルで「人物像」が <details> より先に出ていない") unless index($before, $person_label) >= 0;
  if (defined $sections->{$person_label}) {
    ng($id . " のモーダルで人物像の中身が <details> より先に出ていない")
      unless index($before, $sections->{$person_label}) >= 0;
  }
  ng($id . " のモーダルで「我慢できないこと」が <details> より先に出ていない") unless index($before, $hate_label) >= 0;
  if (defined $sections->{$hate_label}) {
    ng($id . " のモーダルで我慢できないことの中身が <details> より先に出ていない")
      unless index($before, $sections->{$hate_label}) >= 0;
  }
  if ($id eq 'two-machine-dev') {
    my $want = "\xe5\xbc\x95\xe3\x81\x8d\xe7\xb6\x99\xe3\x81\x84\xe3\x81\xa0\xe3\x81\xaf\xe3\x81\x9a\xe3\x81\xae\xe4\xbd\x9c\xe6\xa5\xad\xe3\x81\x8c\xe3\x80\x81\xe3\x82\x82\xe3\x81\x86\xe7\x89\x87\xe6\x96\xb9\xe3\x81\xae\xe3\x83\x9e\xe3\x82\xb7\xe3\x83\xb3\xe3\x81\xa7\xe8\xa6\x8b\xe3\x81\xa4\xe3\x81\x8b\xe3\x82\x89\xe3\x81\xaa\xe3\x81\x84\xe3\x81\x93\xe3\x81\xa8"; # 引き継いだはずの作業が、もう片方のマシンで見つからないこと
    ng("two-machine-dev のモーダルで「引き継いだはずの作業が、もう片方のマシンで見つからないこと」が <details> より先に出ていない")
      unless index($before, $want) >= 0;
  }
  for my $label (@later) {
    my $c = $sections->{$label};
    next unless defined $c;   # そのペルソナに無い見出しは確かめない
    ng($id . " のモーダルで「" . $label . "」が <details> の中に無い") unless index($inside, $label) >= 0;
    ng($id . " のモーダルで「" . $label . "」の中身が <details> の中に無い") unless index($inside, $c) >= 0;
    ng($id . " のモーダルで「" . $label . "」の中身が <details> の外にも出ている") if index($outside, $c) >= 0;
  }
}

if (@ng) {
  print "NG: " . $ng[0] . "\n";
  print "  ($_)\n" for @ng[1 .. $#ng];
  exit 1;
}
print "OK: ペルソナの欄とモーダルが期待どおり\n";
exit 0;
PERL

perl "${D}/check.pl" "${D}/view.html" "${D}/daihon/personas"
exit $?
