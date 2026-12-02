#!/usr/bin/env bash
# daihon-check: browser-view/s2-c1
# def-hash: sha256:f2fefe3ec3cbd43c5de200efb5d82eb01efb6374e98805c3accdc1efe2249975
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから、s2-c1 の操作（perl で
# session-rename を足し、session-start の説明を変え、session-archive を見送りに移して view を作り直す）を踏む。
# view.txt の「前回からの変更」に session-rename（追加）・session-start（変更）・session-archive（見送り、理由つき）
# の 3 件が出て、シナリオの一覧で session-rename の行に「追加」、session-start の行に「変更」の印が付くかを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s2-c1.XXXXXX")" || exit 77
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

# s2-c1 の操作（台本の定義どおり）
(
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon view --out view.html &&
  textutil -convert txt -stdout view.html > view.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: s2-c1 の操作（perl と daihon view --out view.html と textutil）の終了コードが ${rc}" >&2
  exit 1
fi
if [ ! -s view.txt ]; then
  echo "FAIL: view.txt が空か無い" >&2
  exit 1
fi

# view.txt を読んで確かめる。
# - 「前回からの変更」の範囲は、view.txt の「前回からの変更」で始まる行から、次の同じ階層以上の見出しの行の手前まで。
#   見出しの名前と階層は view.html の <h1>〜<h6> から取る（見出しが無ければ、よくある見出しの名前で区切る）。
# - HTML の表は textutil でセルごとの行に分かれるので、1 本ぶんの「まとまり」を id や説明の行から上下に、
#   ほかのシナリオの id・説明が出る行の手前まで広げて取る。
# - 空白の出かたに左右されないよう、比べるときは空白をすべて除く。
perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($txtf, $htmlf) = @ARGV;
  my $slurp = sub { my $f = shift; open(my $fh, "<:encoding(UTF-8)", $f) or die "$f: $!"; local $/; my $s = <$fh>; close $fh; $s };
  my $txt = $slurp->($txtf);
  my $html = $slurp->($htmlf);
  my $norm = sub { my $s = shift; $s =~ s/\s+//g; $s };
  my @L = map { $norm->($_) } split /\n/, $txt;

  # view.html の見出し（階層と文字）
  my @heads;
  while ($html =~ m{<h([1-6])\b[^>]*>(.*?)</h\1\s*>}gis) {
    my ($lv, $t) = ($1, $2);
    $t =~ s/<[^>]*>//g;
    $t =~ s/&nbsp;/ /g; $t =~ s/&amp;/&/g; $t =~ s/&lt;/</g; $t =~ s/&gt;/>/g;
    push @heads, [ $lv, $norm->($t) ];
  }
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
      # 変更の中に、区切りの見出しと同じ文字の小見出しがあれば、その数だけ読み飛ばす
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
  # ほかのシナリオの id を含む行か（依存の書き添えは除く）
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

  my %kind = (
    "session-rename"  => [ "追加", qr/(追加|足した|足し|新規)/ ],
    "session-start"   => [ "変更", qr/(変更|変えた|変わった)/ ],
    "session-archive" => [ "見送り", qr/(見送り|見送った)/ ],
  );
  my $reason = $norm->("片づけるほどセッションを溜める人がいない");
  my $fail = 0;
  my @why;

  # 「前回からの変更」の範囲の候補（目次などで同じ文字が先に出ても取りこぼさないよう、候補ごとに見る）
  my @starts = grep { $L[$_] =~ /^前回からの変更/ } 0 .. $#L;
  if (!@starts) {
    print STDERR "FAIL: view.txt に「前回からの変更」が無い\n";
    exit 1;
  }
  my ($ok_section, $sec_lo, $sec_hi) = (0, -1, -1);
  for my $s (@starts) {
    my $e = $#L; my $seen = 0;
    for my $k ($s + 1 .. $#L) {
      if ($is_end->($L[$k])) { if ($seen < $skip) { $seen++; next } $e = $k - 1; last }
    }
    my @miss;
    for my $id ("session-rename", "session-start", "session-archive") {
      my $found = 0;
      for my $i ($s + 1 .. $e) {
        next if index($L[$i], $id) < 0;
        # この id のまとまり: 前後のほかの id の行の手前まで（見出しの行は含めない、前後 4 行まで）
        my ($lo, $hi) = ($i, $i);
        while ($lo - 1 > $s && $i - $lo < 4 && !$has_other_id->($L[$lo - 1], $id)) { $lo-- }
        while ($hi + 1 <= $e && $hi - $i < 6 && !$has_other_id->($L[$hi + 1], $id)) { $hi++ }
        my $w = join("\n", @L[$lo .. $hi]);
        my $kre = $kind{$id}[1];
        next unless $w =~ $kre;
        next if $id eq "session-archive" && index($w, $reason) < 0;
        $found = 1; last;
      }
      push @miss, $id unless $found;
    }
    if (!@miss) { ($ok_section, $sec_lo, $sec_hi) = (1, $s, $e); last }
    push @why, "「前回からの変更」（" . ($s + 1) . " 行目から）に " . join("・", map {
      $_ eq "session-archive" ? "$_（$kind{$_}[0]・理由「片づけるほどセッションを溜める人がいない」）" : "$_（$kind{$_}[0]）"
    } @miss) . " が見つからない";
  }
  if ($ok_section) {
    print "OK: 前回からの変更に session-rename（追加）・session-start（変更）・session-archive（見送り、理由つき）\n";
  } else {
    print STDERR "FAIL: $_\n" for @why;
    $fail = 1;
    # 一覧を見る範囲から外すのは、最初の候補の範囲にしておく
    $sec_lo = $starts[0];
    $sec_hi = $sec_lo;
    for my $k ($sec_lo + 1 .. $#L) { if ($is_end->($L[$k])) { last } $sec_hi = $k }
  }

  # シナリオの一覧の行の印（「前回からの変更」の範囲の外で見る）
  my $in_sec = sub { my $k = shift; $k >= $sec_lo && $k <= $sec_hi };
  for my $m (["session-rename", "追加"], ["session-start", "変更"]) {
    my ($id, $mark) = @$m;
    my $ok = 0;
    for my $i (0 .. $#L) {
      next if $in_sec->($i);
      next unless index($L[$i], $desc{$id}) >= 0 || (index($L[$i], $id) >= 0 && !$has_other_id->($L[$i], $id));
      my $stop = sub { my $k = shift; $in_sec->($k) || $L[$k] =~ /^見送り/ || $has_other_id->($L[$k], $id) || $has_other_desc->($L[$k], $id) };
      my ($lo, $hi) = ($i, $i);
      while ($lo > 0 && $i - $lo < 6 && !$stop->($lo - 1)) { $lo-- }
      while ($hi < $#L && $hi - $i < 6 && !$stop->($hi + 1)) { $hi++ }
      my $w = join("\n", @L[$lo .. $hi]);
      next if index($w, $id) < 0 || index($w, $desc{$id}) < 0;
      if (index($w, $mark) >= 0) { $ok = 1; last }
    }
    if ($ok) { print "OK: シナリオの一覧で $id の行に「$mark」の印\n" }
    else { print STDERR "FAIL: シナリオの一覧で $id の行（説明「$desc{$id}」）に「$mark」の印が見つからない\n"; $fail = 1 }
  }
  exit($fail ? 1 : 0);
' view.txt view.html
if [ $? -ne 0 ]; then
  echo "FAIL: view.txt に期待どおりの変更の一覧と印が見つからない" >&2
  exit 1
fi

echo "OK: 前回からの変更に 3 件（追加 session-rename・変更 session-start・見送り session-archive 理由つき）が出て、一覧の session-rename に「追加」、session-start に「変更」の印"
exit 0
