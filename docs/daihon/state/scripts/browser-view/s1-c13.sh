#!/usr/bin/env bash
# daihon-check: browser-view/s1-c13
# def-hash: sha256:513d7dcb5a171a26bcba905e0bec5826430757675568521d7a5390baced41d3f
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから view.txt を読み、
#   - 「あなたがやること」に、先行調査 global-hotkey の結果待ちの hotkey-resume の確認
#     （「実キーボードで ctrl+alt+r を押す」もの＝s2-c2 と「OS の確認で入力の監視を許可する」もの＝s1-c1）が 1 つも出ない
#   - シナリオの一覧の hotkey-resume の行に、先行調査の結果待ちであることが出る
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c13.XXXXXX")" || exit 77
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

SP="daihon/spikes/global-hotkey.md"
if [ ! -f "$SP" ]; then
  echo "FAIL: 例の先行調査 $SP が見つからない" >&2
  exit 1
fi

perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($txt_path, $sp_path) = @ARGV;
  sub slurp { my ($p) = @_; open my $fh, "<:encoding(UTF-8)", $p or die "$p: $!"; local $/; my $s = <$fh>; close $fh; $s }
  sub norm { my ($s) = @_; $s =~ s/[\s`]+//g; $s }

  # 比べるときは各行の空白と ` をすべて除く
  my @l = map { norm($_) } split /\n/, slurp($txt_path);

  # 先行調査 global-hotkey の問い（ページは id でなく問いで書くことがあるので、両方を受け付ける）
  my $q = "";
  my $in_q = 0;
  for my $line (split /\n/, slurp($sp_path)) {
    if ($line =~ /^##\s*問い\s*$/) { $in_q = 1; next }
    if ($in_q) { last if $line =~ /^#/; if ($line =~ /\S/) { $q = norm($line); last } }
  }
  if ($q eq "") {
    for my $line (split /\n/, slurp($sp_path)) { if ($line =~ /[？?]\s*$/) { ($q = norm($line)) =~ s/^[-*]//; last } }
  }

  my $fail = 0;

  # ---- 「あなたがやること」の欄 ----
  my $head = -1;
  for my $i (0..$#l) { if (index($l[$i], "あなたがやること") >= 0) { $head = $i; last } }
  if ($head < 0) { print STDERR "FAIL: view.txt に「あなたがやること」の欄が無い\n"; exit 1 }

  my $is_other = sub {
    my ($s) = @_;
    return $s =~ /^(前回見たとき|前回からの変更|進み具合|シナリオ$|シナリオ（|シナリオ\(|承認待ちのペルソナ|承認済みのペルソナ|ペルソナ$|ペルソナ（|ペルソナ\(|見送り（|見送り\(|見送り\d)/;
  };
  my $end = $#l;
  for my $i ($head+1..$#l) { if ($is_other->($l[$i])) { $end = $i - 1; last } }
  my @sec = @l[$head..$end];

  my @bad = (
    [norm("実キーボードで ctrl+alt+r を押す"), "「実キーボードで ctrl+alt+r を押す」確認（hotkey-resume s2-c2）"],
    [norm("OS の確認で入力の監視を許可する"), "「OS の確認で入力の監視を許可する」確認（hotkey-resume s1-c1）"],
    [norm("daihon check hotkey-resume"), "hotkey-resume の確認を記録するコマンド"],
  );
  for my $b (@bad) {
    for my $i (0..$#sec) {
      if (index($sec[$i], $b->[0]) >= 0) {
        print STDERR "FAIL: 「あなたがやること」に $b->[1] が出ている（行 ".($head+$i+1)."「$sec[$i]」）\n";
        $fail = 1; last;
      }
    }
  }

  # ---- シナリオの一覧の hotkey-resume の行 ----
  my $list = -1;
  for my $i ($end+1..$#l) { if ($l[$i] =~ /^シナリオ($|（|\()/) { $list = $i; last } }
  $list = $end + 1 if $list < 0;
  my $row = -1;
  for my $i ($list..$#l) {
    next if index($l[$i], "hotkey-resume") < 0;
    next if $l[$i] =~ /^(このペルソナが使う|daihoncheck)/;
    $row = $i; last;
  }
  if ($row < 0) {
    print STDERR "FAIL: シナリオの一覧に hotkey-resume の行が無い\n"; $fail = 1;
  } else {
    # 行の見出し（説明・優先度・ID）とそのすぐ下の数行（要件や確認の手前まで）を行の中身とみなす
    my $lo = $row - 1 < 0 ? 0 : $row - 1;
    my $hi = $row;
    for my $k ($row+1..($row+4 > $#l ? $#l : $row+4)) {
      last if $l[$k] =~ /^(要件|確認)$/;
      $hi = $k;
    }
    my $win = join("\n", @l[$lo..$hi]);
    my $names_spike = (index($win, "global-hotkey") >= 0) || ($q ne "" && index($win, $q) >= 0);
    my $waits = 0;
    for my $s (@l[$lo..$hi]) { $waits = 1 if index($s, "先行調査") >= 0 && $s =~ /待/ }
    unless ($waits) {
      print STDERR "FAIL: hotkey-resume の行に先行調査の結果待ちであることが出ていない\n"; $fail = 1;
    } elsif (!$names_spike) {
      print STDERR "FAIL: hotkey-resume の行の待ちが先行調査 global-hotkey（の問い）を指していない\n"; $fail = 1;
    }
  }

  exit $fail;
' view.txt "$SP"
txt_rc=$?

if [ "$txt_rc" -ne 0 ]; then
  exit 1
fi
echo "OK: 「あなたがやること」に hotkey-resume の確認（ctrl+alt+r・入力の監視）が出ず、一覧の hotkey-resume の行に先行調査の結果待ちが出ている"
exit 0
