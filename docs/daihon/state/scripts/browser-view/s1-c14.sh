#!/usr/bin/env bash
# daihon-check: browser-view/s1-c14
# def-hash: sha256:70757a1d2c8edb5e4ac07ca485a112d4124d162fc20ac52eba87ce2fa35ca98e
#
# Daihon/examples/v2 を一時ディレクトリに写し、ペルソナ two-machine-dev を消して scenarios.md の
# @two-machine-dev を @solo-dev に寄せ（ペルソナが solo-dev の 1 人だけの台本）、git に 1 回コミットしてから
# `daihon view --out view.html` → textutil で view.txt を作り、
#   - 終了コードが 0
#   - view.txt のシナリオの行（見送りの行を含む）に優先度（一覧に優先度があるもの）と ID が添えられている
#   - シナリオの行に @solo-dev が 1 つも添えられていない
#   - ペルソナの欄に solo-dev が出る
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c14.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try-view-one" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "$WORK/try-view-one" || exit 1

(
  rm daihon/personas/two-machine-dev.md &&
  perl -pi -e 's/\@two-machine-dev/\@solo-dev/g; s/\@solo-dev \@solo-dev/\@solo-dev/g' daihon/scenarios.md &&
  git init -q &&
  git -c user.name=kantoku -c user.email=kantoku@example.invalid add -A &&
  git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（ペルソナを 1 人にしてコミット）の終了コードが ${rc}" >&2
  exit 1
fi

daihon view --out view.html && textutil -convert txt -stdout view.html > view.txt
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: daihon view --out view.html と textutil の終了コードが ${rc}" >&2
  exit 1
fi
if [ ! -s view.txt ]; then
  echo "FAIL: view.txt が空か無い" >&2
  exit 1
fi

perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($txt_path, $list_path) = @ARGV;
  sub slurp { my ($p) = @_; open my $fh, "<:encoding(UTF-8)", $p or die "$p: $!"; local $/; my $s = <$fh>; close $fh; $s }

  # ---- 一覧から（見送りも含めて）シナリオの id と優先度を取る ----
  my @sc;
  for my $line (split /\n/, slurp($list_path)) {
    next unless $line =~ /^-\s+`([a-z0-9][a-z0-9-]*)`\s*(.*?):\s*(.+?)\s*$/;
    my ($id, $mid) = ($1, $2);
    my ($pri) = $mid =~ /\[(P\d)\]/;
    push @sc, { id => $id, pri => $pri };
  }
  if (!@sc) { print STDERR "FAIL: scenarios.md からシナリオが取れない\n"; exit 1 }

  my @r = map { (my $x = $_) =~ s/`//g; $x =~ s/\s+/ /g; $x =~ s/^ | $//g; $x } split /\n/, slurp($txt_path);

  # 欄の見出し（その語だけの行）
  my ($sec_s, $sec_p);
  for my $i (0..$#r) { $sec_s = $i if !defined $sec_s && $r[$i] eq "シナリオ" }
  for my $i (0..$#r) { $sec_p = $i if $r[$i] eq "ペルソナ" && (!defined $sec_s || $i > $sec_s) }
  if (!defined $sec_p) { print STDERR "FAIL: view.txt にペルソナの欄の見出しが無い\n"; exit 1 }
  my $lo = defined $sec_s ? $sec_s : 0;

  my $fail = 0;
  # ---- シナリオの行の添え書き（優先度・ID） ----
  for my $s (@sc) {
    my $re = qr/^(?:P\d )?\Q$s->{id}\E(?: ·|$)/;
    my @cand = grep { $r[$_] =~ $re } ($lo..$sec_p - 1);
    if (!@cand) {
      print STDERR "FAIL: シナリオの一覧に $s->{id} の ID が添えられた行が無い\n"; $fail = 1; next;
    }
    if (defined $s->{pri}) {
      my @ok = grep { $r[$_] =~ /(?<![A-Za-z0-9])\Q$s->{pri}\E(?![0-9])/ } @cand;
      if (!@ok) {
        print STDERR "FAIL: $s->{id} の行に優先度 $s->{pri} が添えられていない（「$r[$cand[0]]」）\n"; $fail = 1;
      }
    }
    for my $i (@cand) {
      if ($r[$i] =~ /\@solo-dev(?![A-Za-z0-9_-])/) {
        print STDERR "FAIL: $s->{id} の行に \@solo-dev が添えられている（行 ".($i+1)."「$r[$i]」）\n"; $fail = 1;
      }
    }
  }

  # ---- シナリオの欄のどこにも @solo-dev が添えられていない ----
  if (defined $sec_s) {
    for my $i ($sec_s..$sec_p - 1) {
      if ($r[$i] =~ /\@solo-dev(?![A-Za-z0-9_-])/) {
        print STDERR "FAIL: シナリオの欄に \@solo-dev がある（行 ".($i+1)."「$r[$i]」）\n"; $fail = 1;
      }
    }
  }

  # ---- ペルソナの欄に solo-dev が出る ----
  my $has = 0;
  for my $i ($sec_p + 1..$#r) { $has = 1 if $r[$i] =~ /(?<![A-Za-z0-9_-])solo-dev(?![A-Za-z0-9_-])/ }
  if (!$has) { print STDERR "FAIL: ペルソナの欄に solo-dev が出ていない\n"; $fail = 1 }

  exit $fail;
' view.txt daihon/scenarios.md
txt_rc=$?

if [ "$txt_rc" -ne 0 ]; then
  exit 1
fi
echo "OK: 終了コード 0 で、シナリオの行（見送りを含む）に優先度と ID が添えられ、@solo-dev は添えられず、ペルソナの欄に solo-dev が出ている"
exit 0
