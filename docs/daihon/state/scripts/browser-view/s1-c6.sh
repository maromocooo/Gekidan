#!/usr/bin/env bash
# daihon-check: browser-view/s1-c6
# def-hash: sha256:2676ca3b6be1c2b164d49bfba811ffca5f6fa4aa2c99292c234a22df44e1238e
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから view.txt を読み、
# 最初の欄が件数つきの「あなたがやること」で、その中に
#   承認（two-machine-dev）、
#   人の確認（done-notify の s2-c2。することと期待「題名に demo、本文に「失敗」と終了コードが、読める大きさで出ている」が分かれて出る）、
#   判断（先行調査 notify-permission が条件つき可で、`sakka consult --spike notify-permission` の打ち方つき）
# が出るかを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c6.XXXXXX")" || exit 77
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

DN="daihon/scenarios/done-notify.md"
TM="daihon/personas/two-machine-dev.md"
for f in "$DN" "$TM"; do
  if [ ! -f "$f" ]; then
    echo "FAIL: 例のファイル $f が見つからない" >&2
    exit 1
  fi
done

perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($txt_path, $dn_path, $tm_path) = @ARGV;
  sub slurp { my ($p) = @_; open my $fh, "<:encoding(UTF-8)", $p or die "$p: $!"; local $/; my $s = <$fh>; close $fh; $s }
  sub norm { my ($s) = @_; $s =~ s/[\s`]+//g; $s }

  # 比べるときは各行の空白と ` をすべて除く
  my @l = map { norm($_) } split /\n/, slurp($txt_path);

  # done-notify の s2-c2 の「すること」（→ の前）を台本から取る
  my $op = "";
  for my $line (split /\n/, slurp($dn_path)) {
    if ($line =~ /\bs2-c2:\s*(.+?)\s*→/) { $op = norm($1); last }
  }
  if ($op eq "") { print STDERR "FAIL: done-notify.md から s2-c2 のすることが取れない\n"; exit 1 }
  my $exp = norm("題名に `demo`、本文に「失敗」と終了コードが、読める大きさで出ている");

  # two-machine-dev の表示名（# 見出し）。ページが id でなく名前で出すこともあるので両方を受け付ける
  my $tm_name = "";
  for my $line (split /\n/, slurp($tm_path)) { if ($line =~ /^#\s+(.+?)\s*$/) { $tm_name = norm($1); last } }

  my $fail = 0;

  # ---- 最初の欄が「あなたがやること」----
  my $head = -1;
  for my $i (0..$#l) { if (index($l[$i], "あなたがやること") >= 0) { $head = $i; last } }
  if ($head < 0) { print STDERR "FAIL: view.txt に「あなたがやること」の欄が無い\n"; exit 1 }

  # ほかの欄の見出し（前回からの変更・進み具合・シナリオ・ペルソナ・見送り）
  my $is_other = sub {
    my ($s) = @_;
    return $s =~ /^(前回見たとき|前回からの変更|前回からの|進み具合|シナリオ$|シナリオ（|シナリオ\(|承認待ちのペルソナ|承認済みのペルソナ|ペルソナ$|ペルソナ（|ペルソナ\(|見送り（|見送り\(|見送り\d)/;
  };
  my $first_other = -1;
  for my $i (0..$#l) { if ($is_other->($l[$i])) { $first_other = $i; last } }
  if ($first_other >= 0 && $first_other < $head) {
    print STDERR "FAIL: 「あなたがやること」（行 ".($head+1)."）より前にほかの欄「$l[$first_other]」（行 ".($first_other+1)."）がある\n";
    $fail = 1;
  }

  # ---- 件数つき ----
  my $cnt_line = $l[$head];
  (my $after = $cnt_line) =~ s/^.*?あなたがやること//;
  my $nx = ""; for my $k ($head+1..$#l) { if ($l[$k] ne "") { $nx = $l[$k]; last } }
  unless ($after =~ /\d/ || $nx =~ /^[（(]?\d+(件|つ|個)?[）)]?$/ || $nx =~ /^\d+件/) {
    print STDERR "FAIL: 「あなたがやること」に件数が付いていない（「${cnt_line}」）\n"; $fail = 1;
  }

  # ---- 欄の範囲: 見出しから次のほかの欄の見出しの手前まで ----
  my $end = $#l;
  for my $i ($head+1..$#l) { if ($is_other->($l[$i])) { $end = $i - 1; last } }
  my @sec = @l[$head..$end];
  my $secj = join("\n", @sec);

  # key を含む行の 15 行前から同じ行までに label がある、を満たす key の行があるか
  my $near = sub {
    my ($label, @keys) = @_;
    for my $i (0..$#sec) {
      my $hit = 0; for my $k (@keys) { next if $k eq ""; $hit = 1 if index($sec[$i], $k) >= 0 }
      next unless $hit;
      for my $j (($i-15 < 0 ? 0 : $i-15)..$i) { return $i if index($sec[$j], $label) >= 0 }
    }
    return -1;
  };

  # 承認（two-machine-dev）
  if (index($secj, "two-machine-dev") < 0 && ($tm_name eq "" || index($secj, $tm_name) < 0)) {
    print STDERR "FAIL: 「あなたがやること」に two-machine-dev が無い\n"; $fail = 1;
  } elsif ($near->("承認", "two-machine-dev", $tm_name) < 0) {
    print STDERR "FAIL: 「あなたがやること」で two-machine-dev が承認として出ていない\n"; $fail = 1;
  }

  # 人の確認（done-notify の s2-c2。することと期待が分かれて出る）
  my $ei = -1; for my $i (0..$#sec) { if (index($sec[$i], $exp) >= 0) { $ei = $i; last } }
  my $oi = -1; for my $i (0..$#sec) { if (index($sec[$i], $op) >= 0) { $oi = $i; last } }
  if ($ei < 0) { print STDERR "FAIL: 「あなたがやること」に done-notify の期待「題名に demo、本文に「失敗」と終了コードが、読める大きさで出ている」が無い\n"; $fail = 1 }
  if ($oi < 0) { print STDERR "FAIL: 「あなたがやること」に done-notify の s2-c2 のすること（${op}）が無い\n"; $fail = 1 }
  if ($ei >= 0 && $oi >= 0) {
    my $split = 0;
    for my $i (0..$#sec) {
      next unless index($sec[$i], $exp) >= 0;
      $split = 1 if index($sec[$i], $op) < 0;
    }
    unless ($split) { print STDERR "FAIL: done-notify の s2-c2 のすることと期待が分けて出ていない（同じ行にある）\n"; $fail = 1 }
    if ($near->("人の確認", $exp) < 0) { print STDERR "FAIL: done-notify の s2-c2 が人の確認として出ていない\n"; $fail = 1 }
  }

  # 判断（先行調査 notify-permission が条件つき可で、sakka consult の打ち方つき）
  my $cmd = norm("sakka consult --spike notify-permission");
  my $npi = -1;
  for my $i (0..$#sec) { if (index($sec[$i], "notify-permission") >= 0 && index($sec[$i], $cmd) < 0) { $npi = $i; last } }
  my $ci = -1; for my $i (0..$#sec) { if (index($sec[$i], $cmd) >= 0) { $ci = $i; last } }
  if ($ci < 0) { print STDERR "FAIL: 「あなたがやること」に `sakka consult --spike notify-permission` の打ち方が無い\n"; $fail = 1 }
  my $anchor = $npi >= 0 ? $npi : $ci;
  if ($anchor < 0) {
    print STDERR "FAIL: 「あなたがやること」に先行調査 notify-permission が無い\n"; $fail = 1;
  } else {
    my $lo = $anchor - 15 < 0 ? 0 : $anchor - 15; my $hi = $anchor + 15 > $#sec ? $#sec : $anchor + 15;
    my $win = join("\n", @sec[$lo..$hi]);
    if (index($win, "条件つき可") < 0) { print STDERR "FAIL: 先行調査 notify-permission が条件つき可として出ていない\n"; $fail = 1 }
    if ($ci >= 0 && ($ci < $lo || $ci > $hi)) { print STDERR "FAIL: sakka consult の打ち方が notify-permission の項目のそばに無い\n"; $fail = 1 }
    if ($near->("判断", "notify-permission") < 0) { print STDERR "FAIL: notify-permission が判断として出ていない\n"; $fail = 1 }
  }

  exit $fail;
' view.txt "$DN" "$TM"
txt_rc=$?

if [ "$txt_rc" -ne 0 ]; then
  exit 1
fi
echo "OK: 最初の欄が件数つきの「あなたがやること」で、承認（two-machine-dev）・人の確認（done-notify、することと期待が別）・判断（notify-permission が条件つき可、sakka consult の打ち方つき）が出ている"
exit 0
