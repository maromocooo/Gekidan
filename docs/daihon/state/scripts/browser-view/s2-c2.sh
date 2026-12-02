#!/usr/bin/env bash
# daihon-check: browser-view/s2-c2
# def-hash: sha256:43343004bda208e08ae6313b4e46ebcd109fbbd93f464e3f4dea6f4de473f5f8
#
# s1-c1 と s2-c1 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミット、
# daihon view、perl で台本を書き換えて daihon view）をしてから、s2-c2 の操作（コミットして
# now.html と --since HEAD~1 の prev.html を作り、textutil でテキストにする）を踏む。
# now.txt は「前回からの変更」が変更なしで、印（追加・変更）の付いた行が無く、
# prev.txt には s2-c1 と同じ 3 件（追加 session-rename・変更 session-start・見送り session-archive 理由つき）と印が出るかを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s2-c2.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "$WORK/try-view" || exit 1

G="git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false"

# 下ごしらえ（s1-c1）
(
  git init -q &&
  $G add -A &&
  $G commit -qm base &&
  daihon view --out view.html &&
  textutil -convert txt -stdout view.html > view.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s1-c1 の daihon view --out view.html と textutil）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s2-c1 の操作、台本の定義どおり）
(
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon view --out view.html &&
  textutil -convert txt -stdout view.html > view.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s2-c1 の perl と daihon view --out view.html と textutil）の終了コードが ${rc}" >&2
  exit 1
fi

# s2-c2 の操作（台本の定義どおり。コミットの名義だけ一時的に与える）
(
  $G add -A &&
  $G commit -qm next &&
  daihon view --out now.html &&
  daihon view --since HEAD~1 --out prev.html &&
  textutil -convert txt -stdout now.html > now.txt &&
  textutil -convert txt -stdout prev.html > prev.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: s2-c2 の操作（git commit・daihon view・textutil）の終了コードが ${rc}" >&2
  exit 1
fi
for f in now.txt prev.txt; do
  if [ ! -s "$f" ]; then
    echo "FAIL: $f が空か無い" >&2
    exit 1
  fi
done

# 確かめ方（s2-c1 の下書きと同じ考え方）:
# - 「前回からの変更」の範囲は、その文字で始まる行から、次の同じ階層以上の見出しの行の手前まで。
#   見出しの名前と階層は HTML の <h1>〜<h6> から取る（見出しが無ければ、よくある見出しの名前で区切る）。
# - 1 本ぶんの「まとまり」は、id や説明の行から上下に、ほかのシナリオの id・説明や見出しの行の手前まで広げて取る。
# - 空白の出かたに左右されないよう、比べるときは空白をすべて除く。
# 引数: モード（now|prev）、txt、html
cat > "$WORK/check.pl" <<'PERL'
use strict; use warnings; use utf8;
my ($mode, $txtf, $htmlf) = @ARGV;
my $slurp = sub { my $f = shift; open(my $fh, "<:encoding(UTF-8)", $f) or die "$f: $!"; local $/; my $s = <$fh>; close $fh; $s };
my $txt = $slurp->($txtf);
my $html = $slurp->($htmlf);
my $norm = sub { my $s = shift; $s =~ s/\s+//g; $s };
my @L = map { $norm->($_) } split /\n/, $txt;

my @heads;
while ($html =~ m{<h([1-6])\b[^>]*>(.*?)</h\1\s*>}gis) {
  my ($lv, $t) = ($1, $2);
  $t =~ s/<[^>]*>//g;
  $t =~ s/&nbsp;/ /g; $t =~ s/&amp;/&/g; $t =~ s/&lt;/</g; $t =~ s/&gt;/>/g;
  push @heads, [ $lv, $norm->($t) ];
}
my %headtxt = map { $_->[1] => 1 } @heads;
my ($term, $skip) = (undef, 0);
my $hi_changes;
for my $i (0 .. $#heads) { if ($heads[$i][1] =~ /^前回からの変更/) { $hi_changes = $i; last } }
my $use_heads = defined $hi_changes;
if ($use_heads) {
  my $lv = $heads[$hi_changes][0];
  for my $j ($hi_changes + 1 .. $#heads) {
    if ($heads[$j][0] <= $lv) { $term = $heads[$j][1]; last }
  }
  if (defined $term) {
    for my $j ($hi_changes + 1 .. $#heads) {
      last if $heads[$j][0] <= $lv;
      $skip++ if $heads[$j][1] eq $term;
    }
  }
}
my $is_end = sub {
  my $l = shift;
  if ($use_heads) { return defined($term) && $l eq $term }
  return $l =~ /^(ペルソナ|シナリオ|承認待ち|承認済み|稼働中)/ ? 1 : 0;
};
my $is_head = sub { my $l = shift; return 1 if $headtxt{$l}; return $l =~ /^(前回からの変更|見送り$|承認待ち$|承認済み$|稼働中$|ペルソナ$|シナリオ$)/ ? 1 : 0 };

my %desc = (
  "session-start"      => "作業セッションを作り、一覧で名前を確かめる",
  "session-handoff"    => "別のマシン向けにセッションを引き継ぎ、そのマシンで続きから再開する",
  "session-archive"    => "終わったセッションを片づける",
  "done-notify"        => "長い作業が終わったら、デスクトップの通知で知る",
  "hotkey-resume"      => "キーボードショートカット1つで、直前のセッションの状態を呼び出す",
  "session-rename"     => "セッションの名前を後から変える",
  "cloud-sync"         => "セッションをクラウドに同期して、どのマシンからでも開く",
  "session-share-link" => "セッションを他の人にURLで共有する",
);
my @ids = sort keys %desc;
my $has_other_id = sub {
  my ($line, $self) = @_;
  for my $o (@ids) {
    next if $o eq $self;
    my $pos = index($line, $o);
    while ($pos >= 0) {
      my $before = substr($line, 0, $pos);
      return 1 unless $before =~ /(依存|after|待ち|あと)[:：]?\S{0,3}$/i;
      $pos = index($line, $o, $pos + 1);
    }
  }
  return 0;
};
my $has_other_desc = sub {
  my ($line, $self) = @_;
  for my $o (@ids) { next if $o eq $self; return 1 if index($line, $desc{$o}) >= 0 }
  return 0;
};
my $sec_end = sub {
  my $s = shift; my $e = $#L; my $seen = 0;
  for my $k ($s + 1 .. $#L) {
    if ($is_end->($L[$k])) { if ($seen < $skip) { $seen++; next } $e = $k - 1; last }
  }
  return $e;
};
# シナリオの一覧で、id の行のまとまり（説明つき）を返す（範囲 [$xlo,$xhi] は除く）
my $row_blocks = sub {
  my ($id, $xlo, $xhi) = @_;
  my $in_sec = sub { my $k = shift; $k >= $xlo && $k <= $xhi };
  my @blocks;
  for my $i (0 .. $#L) {
    next if $in_sec->($i);
    next unless index($L[$i], $desc{$id}) >= 0 || (index($L[$i], $id) >= 0 && !$has_other_id->($L[$i], $id));
    my $stop = sub { my $k = shift; $in_sec->($k) || $is_head->($L[$k]) || $has_other_id->($L[$k], $id) || $has_other_desc->($L[$k], $id) };
    my ($lo, $hi) = ($i, $i);
    while ($lo > 0 && $i - $lo < 6 && !$stop->($lo - 1)) { $lo-- }
    while ($hi < $#L && $hi - $i < 6 && !$stop->($hi + 1)) { $hi++ }
    my $w = join("\n", @L[$lo .. $hi]);
    next if index($w, $id) < 0 || index($w, $desc{$id}) < 0;
    push @blocks, $w;
  }
  return @blocks;
};

my @starts = grep { $L[$_] =~ /^前回からの変更/ } 0 .. $#L;
if (!@starts) { print STDERR "FAIL($mode): 「前回からの変更」が無い\n"; exit 1 }
my $fail = 0;

if ($mode eq "now") {
  # 「前回からの変更」が変更なし（「変更なし」の文字があり、変更として挙がったシナリオが無い）
  my ($ok, $lo, $hi) = (0, -1, -1);
  my @why;
  for my $s (@starts) {
    my $e = $sec_end->($s);
    my $w = join("\n", @L[$s .. $e]);
    my @listed = grep { index($w, $_) >= 0 } @ids;
    if ($w =~ /変更なし|変更はありません|変更はない/ && !@listed) { ($ok, $lo, $hi) = (1, $s, $e); last }
    push @why, "「前回からの変更」（" . ($s + 1) . " 行目から）が変更なしになっていない" . (@listed ? "（挙がっている: " . join("・", @listed) . "）" : "（「変更なし」の文字が無い）");
  }
  if ($ok) { print "OK(now): 前回からの変更は変更なし\n" }
  else {
    print STDERR "FAIL(now): $_\n" for @why; $fail = 1;
    $lo = $starts[0]; $hi = $sec_end->($lo);
  }
  # シナリオの一覧のどの行にも「追加」「変更」の印が無い
  my $seen_rows = 0;
  for my $id (@ids) {
    for my $w ($row_blocks->($id, $lo, $hi)) {
      $seen_rows++;
      for my $mark ("追加", "変更") {
        if (index($w, $mark) >= 0) { print STDERR "FAIL(now): シナリオの一覧で $id の行に「$mark」の印が付いている\n"; $fail = 1 }
      }
    }
  }
  if ($seen_rows == 0) { print STDERR "FAIL(now): シナリオの一覧の行が見つからない\n"; $fail = 1 }
  elsif (!$fail) { print "OK(now): 印の付いた行が無い\n" }
  exit($fail ? 1 : 0);
}

# prev: s2-c1 と同じ 3 件と印
my %kind = (
  "session-rename"  => [ "追加", qr/(追加|足した|足し|新規)/ ],
  "session-start"   => [ "変更", qr/(変更|変えた|変わった)/ ],
  "session-archive" => [ "見送り", qr/(見送り|見送った)/ ],
);
my $reason = $norm->("片づけるほどセッションを溜める人がいない");
my @why;
my ($ok_section, $sec_lo, $sec_hi) = (0, -1, -1);
for my $s (@starts) {
  my $e = $sec_end->($s);
  my @miss;
  for my $id ("session-rename", "session-start", "session-archive") {
    my $found = 0;
    for my $i ($s + 1 .. $e) {
      next if index($L[$i], $id) < 0;
      my ($lo, $hi) = ($i, $i);
      while ($lo - 1 > $s && $i - $lo < 4 && !$has_other_id->($L[$lo - 1], $id)) { $lo-- }
      while ($hi + 1 <= $e && $hi - $i < 6 && !$has_other_id->($L[$hi + 1], $id)) { $hi++ }
      my $w = join("\n", @L[$lo .. $hi]);
      next unless $w =~ $kind{$id}[1];
      next if $id eq "session-archive" && index($w, $reason) < 0;
      $found = 1; last;
    }
    push @miss, $id unless $found;
  }
  if (!@miss) { ($ok_section, $sec_lo, $sec_hi) = (1, $s, $e); last }
  push @why, "「前回からの変更」（" . ($s + 1) . " 行目から）に " . join("・", map {
    $_ eq "session-archive" ? "$_（$kind{$_}[0]・理由つき）" : "$_（$kind{$_}[0]）"
  } @miss) . " が見つからない";
}
if ($ok_section) { print "OK(prev): 前回からの変更に session-rename（追加）・session-start（変更）・session-archive（見送り、理由つき）\n" }
else {
  print STDERR "FAIL(prev): $_\n" for @why; $fail = 1;
  $sec_lo = $starts[0]; $sec_hi = $sec_end->($sec_lo);
}
for my $m (["session-rename", "追加"], ["session-start", "変更"]) {
  my ($id, $mark) = @$m;
  my $ok = grep { index($_, $mark) >= 0 } $row_blocks->($id, $sec_lo, $sec_hi);
  if ($ok) { print "OK(prev): シナリオの一覧で $id の行に「$mark」の印\n" }
  else { print STDERR "FAIL(prev): シナリオの一覧で $id の行（説明「$desc{$id}」）に「$mark」の印が見つからない\n"; $fail = 1 }
}
exit($fail ? 1 : 0);
PERL

fail=0
perl -CSD "$WORK/check.pl" now now.txt now.html || fail=1
perl -CSD "$WORK/check.pl" prev prev.txt prev.html || fail=1
if [ "$fail" -ne 0 ]; then
  echo "FAIL: now.txt か prev.txt が期待どおりでない" >&2
  exit 1
fi

echo "OK: now.txt は前回からの変更が変更なしで印の行が無く、prev.txt には 3 件（追加・変更・見送り理由つき）と印が出る"
exit 0
