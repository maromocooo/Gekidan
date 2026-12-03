#!/usr/bin/env bash
# daihon-check: browser-view/s1-c2
# def-hash: sha256:8ff20bb842e0acdae857d50a469b914efda00167bf0373ee0ae06985029919f2
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから view.txt を読む。
# 進み具合に「手が要る 1・作業中 2・まだ 2（うち詳細なし 1）・通った 0」と「見送り 2 本」が出て、
# シナリオが「手が要る」（人の確認待ちの done-notify）→「作業中」（session-start と、自動のチェックが落ちているだけの session-handoff）→
# 「まだ」（hotkey-resume・session-archive）の順に分かれて並び、見送りの cloud-sync と
# session-share-link が理由つきで別に（「見送り」の見出しの下に）出るかを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c2.XXXXXX")" || exit 77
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

# view.txt を読んで確かめる。空白の出かたに左右されないよう、行ごとに空白をすべて除いて比べる。
# 全角の括弧は半角に寄せる。
perl -CSD -Mutf8 -e '
  use strict; use warnings;
  local $/; my $txt = <STDIN>;
  my @raw = split /\n/, $txt;
  my @l = map { (my $n = $_) =~ s/\s+//g; $n =~ tr/（）/()/; $n } split /\n/, $txt;
  my $fail = 0;
  my $find = sub { my ($re, $from) = @_; $from //= 0; for my $i ($from .. $#l) { return $i if $l[$i] =~ $re } return -1 };

  # ---- 進み具合 ----
  my $pg = $find->(qr/^進み具合$/);
  if ($pg < 0) { print STDERR "FAIL: view.txt に「進み具合」の欄が無い\n"; exit 1; }
  my $sc = $find->(qr/^シナリオ$/, $pg + 1);
  if ($sc < 0) { print STDERR "FAIL: 「進み具合」のあとに「シナリオ」の欄が無い\n"; exit 1; }
  my $prog = join("\n", @l[$pg .. $sc - 1]);
  my @counts = (
    ["手が要る 1",              qr/(^|\n)手が要る1(\n|$)/],
    ["作業中 2",                qr/(^|\n)作業中2(\n|$)/],
    ["まだ 2（うち詳細なし 1）", qr/(^|\n)まだ2\(うち詳細なし1\)(\n|$)/],
    ["通った 0",                qr/(^|\n)通った0(\n|$)/],
    ["見送り 2 本",             qr/(^|\n)見送り2本(\n|$)/],
  );
  for my $c (@counts) {
    if ($prog =~ $c->[1]) { print "OK: 進み具合に「$c->[0]」\n" }
    else { print STDERR "FAIL: 進み具合に「$c->[0]」が無い\n"; $fail = 1 }
  }

  # ---- シナリオの欄: 状態ごとの見出しと、各シナリオの入る見出し ----
  my $end = $find->(qr/^ペルソナ$/, $sc + 1);
  $end = $#l + 1 if $end < 0;
  my %head;  # 見出しの名前 → 行番号（最初のもの）
  my @heads; # [行番号, 名前]
  for my $i ($sc + 1 .. $end - 1) {
    my $name;
    if    ($l[$i] =~ /^手が要る\d+$/)          { $name = "手が要る" }
    elsif ($l[$i] =~ /^作業中\d+$/)            { $name = "作業中" }
    elsif ($l[$i] =~ /^まだ\d+(\(.*\))?$/)     { $name = "まだ" }
    elsif ($l[$i] =~ /^通った\d+$/)            { $name = "通った" }
    elsif ($l[$i] =~ /^見送り\d+本?$/)         { $name = "見送り" }
    next unless defined $name;
    next if exists $head{$name};
    $head{$name} = $i; push @heads, [$i, $name];
  }
  for my $h ("手が要る", "作業中", "まだ", "見送り") {
    unless (exists $head{$h}) { print STDERR "FAIL: シナリオの欄に「${h}」の見出しが無い\n"; $fail = 1 }
  }
  exit 1 if $fail && !(exists $head{"手が要る"} && exists $head{"作業中"} && exists $head{"まだ"} && exists $head{"見送り"});

  if ($head{"手が要る"} < $head{"作業中"} && $head{"作業中"} < $head{"まだ"}) {
    print "OK: シナリオが「手が要る」→「作業中」→「まだ」の順に分かれて並ぶ\n";
  } else {
    print STDERR "FAIL: シナリオの見出しが「手が要る」→「作業中」→「まだ」の順になっていない\n"; $fail = 1;
  }

  # ある行がどの見出しの下にあるか（その行より前で一番近い見出し）
  my $under = sub { my ($i) = @_; my $n = ""; for my $h (@heads) { $n = $h->[1] if $h->[0] < $i } return $n };
  # シナリオの id が最初に出る行（空白を除く前の行で、id の前後が英数字やハイフンでない）
  my $idline = sub {
    my ($id, $from) = @_;
    for my $i ($from .. $end - 1) { return $i if $raw[$i] =~ /(?<![A-Za-z0-9-])\Q$id\E(?![A-Za-z0-9-])/ }
    return -1;
  };
  my @want = (
    ["done-notify", "手が要る"],
    ["session-start", "作業中"], ["session-handoff", "作業中"],
    ["hotkey-resume", "まだ"], ["session-archive", "まだ"],
  );
  for my $w (@want) {
    my ($id, $g) = @$w;
    my $i = $idline->($id, $sc + 1);
    if ($i < 0) { print STDERR "FAIL: シナリオの欄に $id が無い\n"; $fail = 1; next }
    my $u = $under->($i);
    if ($u eq $g) { print "OK: $id は「${g}」の下\n" }
    else { print STDERR "FAIL: $id が「${g}」ではなく「" . ($u eq "" ? "見出しの外" : $u) . "」の下に出る\n"; $fail = 1 }
  }

  # ---- 見送り: 「見送り」の見出しの下に id と理由 ----
  my @declined = (
    ["cloud-sync",
     "アカウントの登録と外部サービスへの送信が要り、spec.mdの制約に反する。2台のあいだはsession-handoffで足りる"],
    ["session-share-link",
     "どのペルソナも他の人と作業を分けない。使う人が出てきたらペルソナから足す"],
  );
  my $dh = $head{"見送り"};
  for my $d (@declined) {
    my ($id, $reason) = @$d;
    my $i = $idline->($id, $dh + 1);
    if ($i < 0) { print STDERR "FAIL: 「見送り」の見出しの下に $id が無い\n"; $fail = 1; next }
    my $u = $under->($i);
    if ($u ne "見送り") { print STDERR "FAIL: $id が「見送り」ではなく「${u}」の下に出る\n"; $fail = 1; next }
    my $lo = $i - 3 > $dh ? $i - 3 : $dh + 1;
    my $hi = $i + 4 < $end - 1 ? $i + 4 : $end - 1;
    my $win = join("", @l[$lo .. $hi]);
    if (index($win, $reason) >= 0) { print "OK: 見送りの $id が理由つきで出る\n" }
    else { print STDERR "FAIL: 見送りの $id の理由が見つからない\n"; $fail = 1 }
  }
  exit($fail ? 1 : 0);
' < view.txt
if [ $? -ne 0 ]; then
  echo "FAIL: view.txt の進み具合かシナリオの並びが期待どおりでない" >&2
  exit 1
fi

echo "OK: 進み具合に状態ごとの数と見送り 2 本が出て、シナリオが手が要る→作業中→まだの順に分かれ、見送りの 2 本が理由つきで別に出る"
exit 0
