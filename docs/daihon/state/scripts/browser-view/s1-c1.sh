#!/usr/bin/env bash
# daihon-check: browser-view/s1-c1
# def-hash: sha256:ab2db51afed03eac8abbfc0429e602447b4d5e172e393bbc9a85379e30a9eddc
#
# Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt を作る（終了コード 0）。
# view.txt のペルソナの欄で、承認待ちの two-machine-dev（「前回の承認から書き換わった」の印つき）が
# 承認済みの solo-dev より上に出て、どちらも人物像と「我慢できないこと」が読め、
# 目的・前提知識・環境・しないことが view.html の <details> の中にあるかを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for cmd in git textutil daihon perl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "SKIP: $cmd が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "$ROOT/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c1.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "$WORK/try-view" || exit 1

(
  git init -q &&
  git -c user.name=kantoku -c user.email=kantoku@example.invalid add -A &&
  git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base &&
  daihon view --out view.html &&
  textutil -convert txt -stdout view.html > view.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: daihon view --out view.html と textutil の終了コードが ${rc}" >&2
  exit 1
fi
if [ ! -s view.txt ] || [ ! -s view.html ]; then
  echo "FAIL: view.txt か view.html が空か無い" >&2
  exit 1
fi

PDIR="daihon/personas"
if [ ! -f "$PDIR/two-machine-dev.md" ] || [ ! -f "$PDIR/solo-dev.md" ]; then
  echo "FAIL: 例のペルソナのファイルが見つからない" >&2
  exit 1
fi

# ---- view.txt: 並び・印・人物像・我慢できないこと ----
# ペルソナのカードの頭 = そのペルソナの id を含み、6 行以内に「人物像」が続く最初の行。
# 比べるときは空白をすべて除く。
perl -CSD -Mutf8 -e '
  use strict; use warnings;
  local $/; my $txt = <STDIN>;
  my @l = map { (my $n = $_) =~ s/\s+//g; $n } split /\n/, $txt;
  my $fail = 0;
  sub card {
    my ($id) = @_;
    for my $i (0..$#l) {
      next unless index($l[$i], $id) >= 0;
      for my $j ($i..($i+6 > $#l ? $#l : $i+6)) {
        return ($i, $j) if index($l[$j], "人物像") >= 0;
      }
    }
    return (-1, -1);
  }
  my ($t, $tp) = card("two-machine-dev");
  my ($s, $sp) = card("solo-dev");
  if ($t < 0) { print STDERR "FAIL: view.txt に two-machine-dev のペルソナのカード（人物像つき）が無い\n"; exit 1; }
  if ($s < 0) { print STDERR "FAIL: view.txt に solo-dev のペルソナのカード（人物像つき）が無い\n"; exit 1; }
  if ($t >= $s) { print STDERR "FAIL: two-machine-dev（行 ".($t+1)."）が solo-dev（行 ".($s+1)."）より上に出ていない\n"; $fail = 1; }

  my $win = sub { my ($a, $b) = @_; $a = 0 if $a < 0; $b = $#l if $b > $#l; join("\n", @l[$a..$b]) };
  # 印と承認の状態はカードの頭のまわり（頭の 10 行前から「人物像」の行まで）で見る
  my $thead = $win->($t-10, $tp);
  my $shead = $win->($s-10, $sp);
  if (index($win->($t-3, $tp), "前回の承認から書き換わった") < 0) {
    print STDERR "FAIL: two-machine-dev のカードに「前回の承認から書き換わった」の印が無い\n"; $fail = 1;
  }
  if (index($thead, "承認待ち") < 0) { print STDERR "FAIL: two-machine-dev が承認待ちとして出ていない\n"; $fail = 1; }
  if (index($shead, "承認済み") < 0) { print STDERR "FAIL: solo-dev が承認済みとして出ていない\n"; $fail = 1; }

  # カードの中身 = 頭から次のカードの頭の手前まで（最大 40 行）
  my $tend = ($s > $t) ? $s - 1 : $t + 40;
  $tend = $t + 40 if $tend > $t + 40;
  my $send = ($t > $s) ? $t - 1 : $s + 40;
  $send = $s + 40 if $send > $s + 40;
  for my $c (["two-machine-dev", $t, $tp, $tend], ["solo-dev", $s, $sp, $send]) {
    my ($id, $h, $p, $e) = @$c;
    $e = $#l if $e > $#l;
    # 人物像の中身: 「人物像」の後ろに文が続く（同じ行の残りか次の空でない行）
    my $rest = $l[$p]; $rest =~ s/^.*?人物像//;
    my $nx = ""; for my $k ($p+1..$e) { if ($l[$k] ne "") { $nx = $l[$k]; last } }
    if ($rest eq "" && ($nx eq "" || $nx =~ /^(目的|前提知識|環境|我慢できないこと|しないこと)$/)) {
      print STDERR "FAIL: $id の人物像の中身が読めない\n"; $fail = 1;
    }
    my $body = $win->($h, $e);
    my $g = index($body, "我慢できないこと");
    if ($g < 0) { print STDERR "FAIL: $id のカードに「我慢できないこと」が無い\n"; $fail = 1; next; }
    my $after = substr($body, $g + length("我慢できないこと"));
    $after =~ s/^\s*//;
    if ($after eq "" || $after =~ /^(使うシナリオ|しないこと)/) {
      print STDERR "FAIL: $id の「我慢できないこと」の中身が読めない\n"; $fail = 1;
    }
    if ($id eq "two-machine-dev" && index($body, "引き継いだはずの作業が、もう片方のマシンで見つからないこと") < 0) {
      print STDERR "FAIL: two-machine-dev の我慢できないこと「引き継いだはずの作業が、もう片方のマシンで見つからないこと」が読めない\n"; $fail = 1;
    }
  }
  exit $fail;
' < view.txt
txt_rc=$?

# ---- view.html: 目的・前提知識・環境・しないことが <details> の中にある ----
# ペルソナの .md から各見出しの最初の中身の行を取り、その行の文と見出しの語が
# 同じ <details>…</details> の中（タグを除いた文）にあるかを見る。
perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($html_path, @md) = @ARGV;
  open my $fh, "<:encoding(UTF-8)", $html_path or die; local $/; my $html = <$fh>; close $fh;
  # <details> の範囲を入れ子も含めて取る
  my @ranges; my @stack;
  while ($html =~ /<(\/?)details\b[^>]*>/gi) {
    if ($1 eq "") { push @stack, $-[0]; }
    elsif (@stack) { my $st = pop @stack; push @ranges, [$st, $+[0]]; }
  }
  sub norm {
    my ($s) = @_;
    $s =~ s/<[^>]*>//g;
    $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&quot;/"/g; $s =~ s/&#39;/\x27/g; $s =~ s/&#x27;/\x27/g; $s =~ s/&nbsp;/ /g; $s =~ s/&amp;/&/g;
    $s =~ s/\s+//g;
    return $s;
  }
  my @texts = map { norm(substr($html, $_->[0], $_->[1] - $_->[0])) } @ranges;
  my $fail = 0;
  for my $f (@md) {
    open my $m, "<:encoding(UTF-8)", $f or die; my $src = <$m>; close $m;
    (my $id) = $f =~ m{([^/]+)\.md$};
    my %sec; my $cur;
    for my $line (split /\n/, $src) {
      if ($line =~ /^##\s+(.+?)\s*$/) { $cur = $1; next; }
      next unless defined $cur;
      next if exists $sec{$cur};
      next if $line =~ /^\s*$/;
      (my $c = $line) =~ s/^\s*[-*]\s+//;
      $c =~ s/`//g;
      $sec{$cur} = $c;
    }
    for my $h ("目的", "前提知識", "環境", "しないこと") {
      next unless exists $sec{$h};
      my $c = $sec{$h}; $c =~ s/\s+//g;
      my $ok = 0;
      for my $t (@texts) { if (index($t, $c) >= 0 && index($t, $h) >= 0) { $ok = 1; last } }
      unless ($ok) { print STDERR "FAIL: $id の「${h}」が view.html の <details> の中に無い\n"; $fail = 1; }
    }
  }
  exit $fail;
' view.html "$PDIR/two-machine-dev.md" "$PDIR/solo-dev.md"
html_rc=$?

if [ "$txt_rc" -ne 0 ] || [ "$html_rc" -ne 0 ]; then
  exit 1
fi
echo "OK: two-machine-dev（印つき）が solo-dev より上に出て、人物像と我慢できないことが読め、目的・前提知識・環境・しないことは <details> の中にある"
exit 0
