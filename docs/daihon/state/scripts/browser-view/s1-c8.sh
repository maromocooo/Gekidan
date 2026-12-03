#!/usr/bin/env bash
# daihon-check: browser-view/s1-c8
# def-hash: sha256:24d6fdfe2b8e6dfcd11d337bc14dbca054b5f8fd77e384415730765fc4f7f4bf
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから view.txt を読み、
#   1. 「前回見たときからの変更」の欄に、はじめて開いたので比べる相手が無いことが出ている
#   2. シナリオの一覧に、変更の印（「追加」「変更」）の付いた行が無い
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c8.XXXXXX")" || exit 77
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

perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($txt_path) = @ARGV;
  open my $fh, "<:encoding(UTF-8)", $txt_path or die "$txt_path: $!"; local $/; my $txt = <$fh>; close $fh;
  # @l は各行の空白をすべて除いたもの（欄の見出しと文を比べる）、@raw はそのまま（印の区切りを見る）
  my @raw = split /\n/, $txt;
  my @l = map { (my $n = $_) =~ s/\s+//g; $n } @raw;
  my $fail = 0;

  # ---- 1. 「前回見たときからの変更」の欄 ----
  # 見出し = 「前回見たときからの変更」「前回からの変更」で始まる最初の行
  my $ch = -1;
  for my $i (0..$#l) {
    if ($l[$i] =~ /^前回(見たとき)?から(の)?変更/) { $ch = $i; last }
  }
  if ($ch < 0) {
    print STDERR "FAIL: view.txt に「前回見たときからの変更」の欄が無い\n"; $fail = 1;
  } else {
    # 欄の範囲: 見出しから「進み具合」「シナリオ」「ペルソナ」の見出しの手前まで（最大 30 行）
    my $end = $ch + 30; $end = $#l if $end > $#l;
    for my $i ($ch+1..$end) {
      if ($l[$i] =~ /^(進み具合|シナリオ|ペルソナ)$/) { $end = $i - 1; last }
    }
    my $sec = join("\n", @l[$ch..$end]);
    my $first = ($sec =~ /(はじめて|初めて|初回)/);
    my $none  = ($sec =~ /比べる.{0,8}?(が|は)(無|な|ありません)|比較.{0,8}?(が|は)(無|な|ありません)/);
    unless ($first && $none) {
      my $shown = join(" / ", grep { $_ ne "" } @l[$ch..($ch+3 > $end ? $end : $ch+3)]);
      print STDERR "FAIL: 「前回見たときからの変更」に、はじめて開いたので比べる相手が無いことが出ていない（出ていたもの: ${shown}）\n";
      $fail = 1;
    }
  }

  # ---- 2. シナリオの一覧に変更の印の付いた行が無い ----
  # 一覧の範囲: 「進み具合」より後の「シナリオ」の見出しから「ペルソナ」の見出しの手前まで
  my $pg = -1; for my $i (0..$#l) { if ($l[$i] =~ /^進み具合/) { $pg = $i; last } }
  my $ls = -1;
  for my $i (($pg < 0 ? 0 : $pg)..$#l) { if ($l[$i] =~ /^シナリオ$/) { $ls = $i; last } }
  if ($ls < 0) {
    print STDERR "FAIL: view.txt にシナリオの一覧が見つからない\n"; $fail = 1;
  } else {
    my $le = $#l;
    for my $i ($ls+1..$#l) { if ($l[$i] =~ /^ペルソナ/) { $le = $i - 1; last } }
    my $sep = qr/[\s·・|｜\[\]［］()（）【】「」〔〕:：]/;
    for my $i ($ls..$le) {
      my $s = $raw[$i]; $s =~ s/^\s+|\s+$//g;
      # 印 = 「追加」「変更」が行の頭にある（textutil は行の頭の印を説明とくっつけて出すことがある）か、
      #       単独の語として行の終わり・空白や区切りの隣にある
      if ($s =~ /^(追加|変更)/ || $s =~ /(^|$sep)(追加|変更)($|$sep)/) {
        print STDERR "FAIL: シナリオの一覧に変更の印の付いた行がある（行 ".($i+1)."：${s}）\n";
        $fail = 1;
      }
    }
  }
  exit $fail;
' view.txt
txt_rc=$?

if [ "$txt_rc" -ne 0 ]; then
  exit 1
fi
echo "OK: 「前回見たときからの変更」に、はじめて開いたので比べる相手が無いことが出て、シナリオの一覧に変更の印の付いた行が無い"
exit 0
