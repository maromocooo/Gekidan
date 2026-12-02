#!/usr/bin/env bash
# daihon-check: browser-view/s1-c10
# def-hash: sha256:1d1e23838279f82d27116535231b97ea06380013011bb01937dfa08798ca3ce0
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから、view.txt の session-handoff の行の中身を読み、
#   - 要件 r1〜r3 の文が出る（文は例の daihon/scenarios/session-handoff.md の「## 要件」から取る）
#   - s2-c1 は「落ちた」で、強いモデル（claude）が付けたことと理由
#     「実機の 2 台では SAMPLE_CLI_HOME がホームの下にあり、push しても引き継ぎの記録がもう 1 台に届かない」が出る
#   - s1-c2 は「通った」で、スクリプトの再実行で確かめたことが出る
#   - s2-c2 は人の確認がまだであることが出る
# を確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c10.XXXXXX")" || exit 77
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
  echo "FAIL: 下ごしらえ（daihon view --out view.html と textutil）の終了コードが ${rc}" >&2
  exit 1
fi
if [ ! -s view.txt ]; then
  echo "FAIL: view.txt が空か無い" >&2
  exit 1
fi
for f in daihon/scenarios.md daihon/scenarios/session-handoff.md; do
  if [ ! -f "$f" ]; then
    echo "FAIL: 例の $f が見つからない" >&2
    exit 1
  fi
done

perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($txt_path, $list_path, $detail_path) = @ARGV;
  sub slurp { my ($p) = @_; open my $fh, "<:encoding(UTF-8)", $p or die "$p: $!"; local $/; my $s = <$fh>; close $fh; $s }
  # 比べるときは空白と ` をすべて除く
  sub norm { my ($s) = @_; $s =~ s/[\s`]+//g; $s }
  my $idre = sub { my ($id) = @_; qr/(?<![A-Za-z0-9_-])\Q$id\E(?![A-Za-z0-9_-])/ };

  # ---- 一覧からシナリオ id と優先度を取る（行のかたまりの区切りに使う）----
  my %pri;
  for my $line (split /\n/, slurp($list_path)) {
    next unless $line =~ /^-\s+`([a-z0-9][a-z0-9-]*)`\s*(.*?):\s*(.+?)\s*$/;
    my ($id, $mid) = ($1, $2);
    my ($p) = $mid =~ /\[(P\d)\]/;
    $pri{$id} = $p // "";
  }
  if (!exists $pri{"session-handoff"}) { print STDERR "FAIL: scenarios.md に session-handoff が無い\n"; exit 1 }

  # ---- 詳細から要件 r1〜r3 の文を取る ----
  my %req;
  my $in = 0;
  for my $line (split /\n/, slurp($detail_path)) {
    if ($line =~ /^##\s/) { $in = ($line =~ /^##\s*要件/) ? 1 : 0; next }
    next unless $in;
    $req{$1} = $2 if $line =~ /^-\s+(r\d+):\s*(.+?)\s*$/;
  }
  for my $r (qw(r1 r2 r3)) {
    if (!defined $req{$r}) { print STDERR "FAIL: session-handoff.md の要件に $r が無い\n"; exit 1 }
  }

  my @r = map { (my $x = $_) =~ s/`//g; $x =~ s/\s+/ /g; $x } split /\n/, slurp($txt_path);
  my @l = map { norm($_) } @r;

  # 行の添え書き（優先度と id がそろう行）の行番号
  my $meta_line = sub {
    my ($id) = @_;
    my $re = $idre->($id);
    for my $i (0..$#r) {
      next unless $r[$i] =~ $re;
      next if $pri{$id} ne "" && $r[$i] !~ /(?<![A-Za-z0-9])\Q$pri{$id}\E(?![0-9])/;
      return $i;
    }
    return undef;
  };
  my $st = $meta_line->("session-handoff");
  if (!defined $st) { print STDERR "FAIL: view.txt に session-handoff の行（P0 と id）が無い\n"; exit 1 }
  # 行の中身: 添え書きの行から、次に出るほかのシナリオの添え書きの行の手前まで
  my $en = $#r;
  for my $i ($st+1..$#r) {
    my $hit = 0;
    for my $id (keys %pri) {
      next if $id eq "session-handoff";
      next unless $r[$i] =~ $idre->($id);
      next if $pri{$id} ne "" && $r[$i] !~ /(?<![A-Za-z0-9])\Q$pri{$id}\E(?![0-9])/;
      $hit = 1; last;
    }
    if ($hit) { $en = $i - 1; last }
  }
  my $blk = join("", @l[$st..$en]);

  my $fail = 0;
  # ---- 要件の文 ----
  for my $r (qw(r1 r2 r3)) {
    if (index($blk, norm($req{$r})) < 0) {
      print STDERR "FAIL: session-handoff の行の中身に要件 $r の文「$req{$r}」が無い\n"; $fail = 1;
    }
  }

  # ---- チェックの位置 ----
  my %pos;
  for my $c (qw(s1-c1 s1-c2 s2-c1 s2-c2)) {
    my $re = $idre->($c);
    for my $i ($st..$en) { if ($r[$i] =~ $re) { $pos{$c} = $i; last } }
  }
  my @order = sort { $pos{$a} <=> $pos{$b} } grep { defined $pos{$_} } keys %pos;
  for my $c (qw(s1-c2 s2-c1 s2-c2)) {
    if (!defined $pos{$c}) { print STDERR "FAIL: session-handoff の行の中身に $c が無い\n"; $fail = 1 }
  }
  # $c の前のかたまり（前のチェックの行の次から $c の行まで、と $c の次の行）と、後ろのかたまり（$c の行から次のチェックの行の手前まで）
  my $around = sub {
    my ($c) = @_;
    my $i = $pos{$c};
    my ($prev, $next) = ($st, $en + 1);
    for my $k (0..$#order) {
      next unless $order[$k] eq $c;
      $prev = $pos{$order[$k-1]} + 1 if $k > 0;
      $next = $pos{$order[$k+1]} if $k < $#order;
    }
    my $hi = $i + 1 < $next ? $i + 1 : $i;
    my $before = join("", @l[$prev..$hi]);
    my $after  = join("", @l[$i..$next-1]);
    return ($before, $after);
  };

  if (defined $pos{"s2-c1"}) {
    my ($b, $a) = $around->("s2-c1");
    if (index($b, "落ちた") < 0) { print STDERR "FAIL: s2-c1 が「落ちた」と出ていない\n"; $fail = 1 }
    if (index($a, "強いモデル") < 0 || $a !~ /(?<![A-Za-z0-9_-])claude(?![A-Za-z0-9_-])/) {
      print STDERR "FAIL: s2-c1 を強いモデル（claude）が付けたことが出ていない\n"; $fail = 1;
    }
    my $why = norm("実機の 2 台では SAMPLE_CLI_HOME がホームの下にあり、push しても引き継ぎの記録がもう 1 台に届かない");
    if (index($a, $why) < 0) { print STDERR "FAIL: s2-c1 の理由「実機の 2 台では SAMPLE_CLI_HOME がホームの下にあり…届かない」が出ていない\n"; $fail = 1 }
  }
  if (defined $pos{"s1-c2"}) {
    my ($b, $a) = $around->("s1-c2");
    if (index($b, "通った") < 0) { print STDERR "FAIL: s1-c2 が「通った」と出ていない\n"; $fail = 1 }
    if (index($a, "スクリプト") < 0 || index($a, "再実行") < 0) {
      print STDERR "FAIL: s1-c2 をスクリプトの再実行で確かめたことが出ていない\n"; $fail = 1;
    }
  }
  if (defined $pos{"s2-c2"}) {
    my ($b, $a) = $around->("s2-c2");
    if (index($a, "人の確認") < 0 || index($b.$a, "まだ") < 0) {
      print STDERR "FAIL: s2-c2 が人の確認がまだであると出ていない\n"; $fail = 1;
    }
  }
  exit $fail;
' view.txt daihon/scenarios.md daihon/scenarios/session-handoff.md
txt_rc=$?

if [ "$txt_rc" -ne 0 ]; then
  exit 1
fi
echo "OK: session-handoff の行の中身に要件 r1〜r3 の文と、s2-c1（落ちた・強いモデル claude・理由）、s1-c2（通った・スクリプトの再実行）、s2-c2（人の確認がまだ）が出ている"
exit 0
