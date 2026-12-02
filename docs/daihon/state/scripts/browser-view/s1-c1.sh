#!/usr/bin/env bash
# daihon-check: browser-view/s1-c1
# def-hash: sha256:9fc7462f129356b4fe79e84d97456095c97c70a062a076c8af78667f8d73cd26
#
# Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt を作る（終了コード 0 を確かめる）。
# view.txt の「承認待ち」の下に two-machine-dev（承認後に変更あり）がその人物像とともに出て、
# そのあとの「承認済み」の下に solo-dev が出るかを確かめる。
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c1.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "$WORK/try-view" || exit 1

(
  git init -q &&
  git -c user.name=kantoku -c user.email=kantoku@example.invalid add -A &&
  git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false commit -qm base &&
  daihon view --out view.html &&
  textutil -convert txt -stdout view.html > view.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 手順（git の準備・daihon view --out view.html・textutil）の終了コードが ${rc}" >&2
  exit 1
fi
echo "OK: 手順の終了コードが 0"
if [ ! -s view.txt ]; then
  echo "FAIL: view.txt が空か無い" >&2
  exit 1
fi

# 空白の出かたに左右されないよう、行ごとに空白をすべて除いて比べる。
# 「承認待ち」「承認済み」は行の頭に出る見出しとして探す（要点の行の中の言葉は見出しとみなさない）。
perl -CSD -Mutf8 -e '
  use strict; use warnings;
  local $/; my $txt = <STDIN>;
  my @lines = map { (my $n = $_) =~ s/\s+//g; $n } split /\n/, $txt;
  my $persona = "家のLinuxのデスクトップと、持ち歩くmacOSのノートPCを使い分けて開発している";

  my @wait = grep { $lines[$_] =~ /^承認待ち/ } 0 .. $#lines;
  if (!@wait) { print STDERR "FAIL: 「承認待ち」の見出しが無い\n"; exit 1 }

  my $why = "";
  for my $w (@wait) {
    my ($done) = grep { $lines[$_] =~ /^承認済み/ } ($w + 1) .. $#lines;
    if (!defined $done) { $why = "「承認待ち」のあとに「承認済み」の見出しが無い"; next }
    my $sec = join("\n", @lines[($w + 1) .. ($done - 1)]);
    my @miss;
    push @miss, "two-machine-dev" if index($sec, "two-machine-dev") < 0;
    push @miss, "「承認後に変更あり」" if index($sec, "承認後に変更あり") < 0;
    push @miss, "人物像「$persona」" if index($sec, $persona) < 0;
    if (@miss) { $why = "「承認待ち」の下（「承認済み」の手前まで）に " . join("・", @miss) . " が無い"; next }
    my $rest = join("\n", @lines[($done + 1) .. $#lines]);
    if (index($rest, "solo-dev") < 0) { $why = "「承認済み」の下に solo-dev が無い"; next }
    print "OK: 「承認待ち」の下に two-machine-dev（承認後に変更あり）と人物像\n";
    print "OK: そのあとの「承認済み」の下に solo-dev\n";
    exit 0;
  }
  print STDERR "FAIL: $why\n";
  exit 1;
' < view.txt
if [ $? -ne 0 ]; then
  echo "FAIL: view.txt に期待どおりの並びが見つからない" >&2
  exit 1
fi

echo "OK: 終了コード 0 で、承認待ちに two-machine-dev（承認後に変更あり・人物像つき）、そのあとの承認済みに solo-dev が出る"
exit 0
