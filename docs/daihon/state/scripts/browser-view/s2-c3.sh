#!/usr/bin/env bash
# daihon-check: browser-view/s2-c3
# def-hash: sha256:656538fef57466eb2780a811f3d954d5f94ba7c8999a8d4f0d10a2bc2b80796b
#
# s1-c1 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` で 1 回目の「見た回」を作る）と s2-c1 の操作（commit しない変更 4 件と
# `daihon view --out view.html --visit-gap 2s`）を踏んでから、間をあけずに s2-c3 の操作
# `daihon view --out view2.html --visit-gap 2s` → textutil で view2.txt を作る。
# view2.txt にも s2-c1 と同じ 4 件（追加 session-rename・変更 session-start・見送り session-archive 理由つき・
# 落ちた done-notify s2-c2 理由つき）と、一覧の印（session-rename に「追加」、session-start に「変更」）が出るかを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s2-c3.XXXXXX")" || exit 77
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

# 下ごしらえ（s2-c1 の操作。台本の定義どおり。commit はしない）
(
  sleep 3 &&
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' &&
  daihon view --out view.html --visit-gap 2s &&
  textutil -convert txt -stdout view.html > view.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s2-c1 の perl・daihon check・daihon view --visit-gap 2s・textutil）の終了コードが ${rc}" >&2
  exit 1
fi

# s2-c3 の操作（間をあけずに開き直す）
(
  daihon view --out view2.html --visit-gap 2s &&
  textutil -convert txt -stdout view2.html > view2.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: s2-c3 の操作（daihon view --out view2.html --visit-gap 2s と textutil）の終了コードが ${rc}" >&2
  exit 1
fi
if [ ! -s view2.txt ] || [ ! -s view2.html ]; then
  echo "FAIL: view2.txt か view2.html が空か無い" >&2
  exit 1
fi

# 確かめ方（s2-c1 と同じ確かめ方を view2.txt に当てる）:
# - 「前回見たときからの変更」の範囲は、その文字で始まる行から、次の同じ階層以上の見出しの行の手前まで。
#   見出しの名前と階層は view2.html の <h1>〜<h6> から取る（見出しが無ければ、よくある欄の名前で区切る）。
# - 1 件ぶんの「まとまり」は、id や説明の行から上下に、ほかのシナリオの id・説明の行の手前まで広げて取る。
# - 空白の出かたに左右されないよう、比べるときは空白をすべて除く。
cat > "$WORK/check.pl" <<'PERL'
use strict; use warnings; use utf8;
my ($txtf, $htmlf) = @ARGV;
my $slurp = sub { my $f = shift; open(my $fh, "<:encoding(UTF-8)", $f) or die "$f: $!"; local $/; my $s = <$fh>; close $fh; $s };
my $txt = $slurp->($txtf);
my $html = $slurp->($htmlf);
my $norm = sub { my $s = shift; $s =~ s/\s+//g; $s };
my @L = map { $norm->($_) } split /\n/, $txt;
my $TITLE = "前回見たときからの変更";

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
for my $i (0 .. $#heads) { if (index($heads[$i][1], $TITLE) == 0) { $hi_changes = $i; last } }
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
  return $l =~ /^(進み具合|シナリオ|ペルソナ|承認待ち|承認済み)$/ ? 1 : 0;
};
my $is_head = sub { my $l = shift; return 1 if $headtxt{$l}; return $l =~ /^(前回見たときからの変更|前回からの変更|見送り\d*本?$|進み具合$|ペルソナ$|シナリオ$)/ ? 1 : 0 };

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

my @starts = grep { index($L[$_], $TITLE) == 0 } 0 .. $#L;
if (!@starts) { print STDERR "FAIL: view.txt に「${TITLE}」の欄が無い\n"; exit 1 }

my $fail = 0;
my %kind = (
  "session-rename"  => [ "追加", qr/(追加|足した|足し|新規)/ ],
  "session-start"   => [ "変更", qr/(変更|変えた|変わった)/ ],
  "session-archive" => [ "見送り", qr/(見送り|見送った)/ ],
  "done-notify"     => [ "落ちた確認 s2-c2", qr/(落ち|失敗|fail)/i ],
);
my %need = (
  "session-archive" => [ $norm->("片づけるほどセッションを溜める人がいない") ],
  "done-notify"     => [ "s2-c2", $norm->("本文の字が小さい") ],
);
my @order = ("session-rename", "session-start", "session-archive", "done-notify");
my @why;
my ($ok_section, $sec_lo, $sec_hi) = (0, -1, -1);
for my $s (@starts) {
  my $e = $sec_end->($s);
  my @miss;
  for my $id (@order) {
    my $found = 0;
    for my $i ($s + 1 .. $e) {
      next unless index($L[$i], $id) >= 0 || index($L[$i], $desc{$id}) >= 0;
      my ($lo, $hi) = ($i, $i);
      while ($lo - 1 > $s && $i - $lo < 4 && !$has_other_id->($L[$lo - 1], $id) && !$has_other_desc->($L[$lo - 1], $id)) { $lo-- }
      while ($hi + 1 <= $e && $hi - $i < 6 && !$has_other_id->($L[$hi + 1], $id) && !$has_other_desc->($L[$hi + 1], $id)) { $hi++ }
      my $w = join("\n", @L[$lo .. $hi]);
      next if index($w, $id) < 0;
      next unless $w =~ $kind{$id}[1];
      my $all = 1;
      for my $n (@{ $need{$id} || [] }) { $all = 0 if index($w, $n) < 0 }
      next unless $all;
      $found = 1; last;
    }
    push @miss, $id unless $found;
  }
  if (!@miss) { ($ok_section, $sec_lo, $sec_hi) = (1, $s, $e); last }
  push @why, "「${TITLE}」（" . ($s + 1) . " 行目から）に " . join("・", map {
    $_ eq "session-archive" ? "${_}（見送り・理由「片づけるほどセッションを溜める人がいない」）"
    : $_ eq "done-notify"   ? "done-notify の s2-c2（落ちた・理由「本文の字が小さい」）"
    : "${_}（$kind{$_}[0]）"
  } @miss) . " が見つからない";
}
if ($ok_section) {
  print "OK: $TITLE に session-rename（追加）・session-start（変更）・session-archive（見送り、理由つき）・done-notify の s2-c2（落ちた、理由つき）\n";
} else {
  print STDERR "FAIL: $_\n" for @why; $fail = 1;
  $sec_lo = $starts[0]; $sec_hi = $sec_end->($sec_lo);
}

# シナリオの一覧の行の印（「前回見たときからの変更」の範囲の外で見る）
my $in_sec = sub { my $k = shift; $k >= $sec_lo && $k <= $sec_hi };
for my $m (["session-rename", "追加"], ["session-start", "変更"]) {
  my ($id, $mark) = @$m;
  my $ok = 0;
  for my $i (0 .. $#L) {
    next if $in_sec->($i);
    next unless index($L[$i], $desc{$id}) >= 0 || (index($L[$i], $id) >= 0 && !$has_other_id->($L[$i], $id));
    my $stop = sub { my $k = shift; $in_sec->($k) || $is_head->($L[$k]) || $has_other_id->($L[$k], $id) || $has_other_desc->($L[$k], $id) };
    my ($lo, $hi) = ($i, $i);
    while ($lo > 0 && $i - $lo < 6 && !$stop->($lo - 1)) { $lo-- }
    while ($hi < $#L && $hi - $i < 6 && !$stop->($hi + 1)) { $hi++ }
    my $w = join("\n", @L[$lo .. $hi]);
    next if index($w, $id) < 0 || index($w, $desc{$id}) < 0;
    if (index($w, $mark) >= 0) { $ok = 1; last }
  }
  if ($ok) { print "OK: シナリオの一覧で $id の行に「${mark}」の印\n" }
  else { print STDERR "FAIL: シナリオの一覧で $id の行（説明「$desc{$id}」）に「${mark}」の印が見つからない\n"; $fail = 1 }
}
exit($fail ? 1 : 0);
PERL

perl -CSD "$WORK/check.pl" view2.txt view2.html
if [ $? -ne 0 ]; then
  echo "FAIL: 同じ回の中で開き直した view2.txt に、s2-c1 と同じ 4 件と一覧の印が見つからない" >&2
  exit 1
fi

echo "OK: 同じ回の中で開き直した view2.txt にも、前回見たときからの変更 4 件（追加 session-rename・変更 session-start・見送り session-archive 理由つき・落ちた done-notify s2-c2 理由つき）と一覧の印（session-rename に「追加」、session-start に「変更」）が残っている"
exit 0
