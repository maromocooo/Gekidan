#!/usr/bin/env bash
# daihon-check: browser-view/s1-c9
# def-hash: sha256:ff4145ff4fb8f3a89fcb7c4517ce6060f34b00ec25f08b4df4abcc9706076e03
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから view.txt の各行を読み、
#   - 一覧（scenarios.md）のどのシナリオの行も、日本語の説明が先に出て、そのあとに優先度・ID・ペルソナが添えられる
#     （session-handoff なら P0・session-handoff・@two-machine-dev）
#   - session-archive の行の待ちが、ID の session-start ではなく「作業セッションを作り、一覧で確かめる」が通るのを待っている、と書かれる
#   - hotkey-resume の行に、先行調査の問いの結果を待っていることが出る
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c9.XXXXXX")" || exit 77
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
if [ ! -f daihon/scenarios.md ]; then
  echo "FAIL: 例の daihon/scenarios.md が見つからない" >&2
  exit 1
fi

perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($txt_path, $list_path) = @ARGV;
  sub slurp { my ($p) = @_; open my $fh, "<:encoding(UTF-8)", $p or die "$p: $!"; local $/; my $s = <$fh>; close $fh; $s }
  # 比べるときは空白と ` をすべて除く
  sub norm { my ($s) = @_; $s =~ s/[\s`]+//g; $s }

  # ---- 一覧からシナリオ（id・優先度・ペルソナ・説明）を取る ----
  my @sc;
  for my $line (split /\n/, slurp($list_path)) {
    next unless $line =~ /^-\s+`([a-z0-9][a-z0-9-]*)`\s*(.*?):\s*(.+?)\s*$/;
    my ($id, $mid, $desc) = ($1, $2, $3);
    my ($pri) = $mid =~ /\[(P\d)\]/;
    my @per = $mid =~ /(@[A-Za-z0-9_-]+)/g;
    push @sc, { id => $id, pri => $pri, per => \@per, desc => norm($desc) };
  }
  if (!@sc) { print STDERR "FAIL: scenarios.md からシナリオが取れない\n"; exit 1 }

  # @r: ` を除いて空白を 1 つにまとめた行（ID の切れ目を見る用）。@l: 空白も除いた行（文を比べる用）
  my @r = map { (my $x = $_) =~ s/`//g; $x =~ s/\s+/ /g; $x } split /\n/, slurp($txt_path);
  my @l = map { norm($_) } @r;
  my $idre = sub { my ($id) = @_; qr/(?<![A-Za-z0-9_-])\Q$id\E(?![A-Za-z0-9_-])/ };

  my $fail = 0;
  my %meta;   # id => 行の添え書き（優先度・ID・ペルソナ）の行番号
  for my $s (@sc) {
    my $re = $idre->($s->{id});
    my @cand;
    for my $i (0..$#l) {
      next unless $r[$i] =~ $re;
      next if defined $s->{pri} && $r[$i] !~ /(?<![A-Za-z0-9])\Q$s->{pri}\E(?![0-9])/;
      my $ok = 1; for my $p (@{$s->{per}}) { $ok = 0 if $r[$i] !~ /\Q$p\E(?![A-Za-z0-9_-])/ }
      push @cand, $i if $ok;
    }
    if (!@cand) {
      print STDERR "FAIL: $s->{id} の行に、優先度・ID・ペルソナ（".join("・", grep { defined } ($s->{pri}, $s->{id}, @{$s->{per}}))."）がそろって添えられていない\n";
      $fail = 1; next;
    }
    my $found = -1;
    for my $i (@cand) {
      # 同じ行で説明が ID より前にある
      if ($r[$i] =~ $re && index(norm(substr($r[$i], 0, $-[0])), $s->{desc}) >= 0) { $found = $i; last }
      # 直前の空でない行が説明（ID を含まない）
      my $k = $i - 1; $k-- while $k >= 0 && $l[$k] eq "";
      if ($k >= 0 && index($l[$k], $s->{desc}) >= 0 && $r[$k] !~ $re) { $found = $i; last }
    }
    if ($found < 0) {
      print STDERR "FAIL: $s->{id} の行で、日本語の説明が優先度・ID・ペルソナより先に出ていない\n";
      $fail = 1; next;
    }
    $meta{$s->{id}} = $found;
  }

  # 行のかたまり: 添え書きの行から、次のシナリオの添え書きの行の手前まで
  my @starts = sort { $a <=> $b } values %meta;
  my $block = sub {
    my ($id) = @_;
    my $st = $meta{$id}; return () unless defined $st;
    my $en = $#l; for my $x (@starts) { if ($x > $st) { $en = $x - 1; last } }
    return ($st, $en);
  };

  # ---- session-archive の待ち ----
  my $wait_desc = norm("作業セッションを作り、一覧で確かめる");
  my ($as, $ae) = $block->("session-archive");
  if (defined $as) {
    my $ok = 0; my $bad = 0;
    my $ssre = $idre->("session-start");
    for my $i ($as..$ae) {
      $ok = 1 if index($l[$i], $wait_desc) >= 0 && index($l[$i], "通る") >= 0 && index($l[$i], "待") >= 0;
      if (index($l[$i], "待") >= 0 && $r[$i] =~ $ssre) { $bad = 1; print STDERR "FAIL: session-archive の行の待ちが ID の session-start で書かれている（「$l[$i]」）\n" }
    }
    print STDERR "FAIL: session-archive の行に「作業セッションを作り、一覧で確かめる」が通るのを待っている、と書かれていない\n" unless $ok;
    $fail = 1 if $bad || !$ok;
  }

  # ---- hotkey-resume の先行調査待ち ----
  my $q = norm("端末を前に出していなくても、常駐させた sample-cli のプロセスがグローバルなキーボードショートカットを受け取れるか？");
  my ($hs, $he) = $block->("hotkey-resume");
  if (defined $hs) {
    my $ok = 0;
    for my $i ($hs..$he) {
      next unless index($l[$i], $q) >= 0;
      my $lo = $i - 1 < $hs ? $hs : $i - 1; my $hi = $i + 1 > $he ? $he : $i + 1;
      my $w = join("", @l[$lo..$hi]);
      $ok = 1 if index($w, "結果") >= 0 && index($w, "待") >= 0;
    }
    print STDERR "FAIL: hotkey-resume の行に、先行調査の問い「端末を前に出していなくても…受け取れるか？」の結果を待っていることが出ていない\n" unless $ok;
    $fail = 1 unless $ok;
  }

  exit $fail;
' view.txt daihon/scenarios.md
txt_rc=$?

if [ "$txt_rc" -ne 0 ]; then
  exit 1
fi
echo "OK: どのシナリオの行も説明が先で優先度・ID・ペルソナが添えられ、session-archive の待ちは説明で、hotkey-resume は先行調査の問いの結果待ちと出ている"
exit 0
