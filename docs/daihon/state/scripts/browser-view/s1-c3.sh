#!/usr/bin/env bash
# daihon-check: browser-view/s1-c3
# def-hash: sha256:23854c0f3d87d92b7c2672aec6268e230248eab545f7102961c607f84cd3bedb
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから、
#   grep -Eci 'https?://' view.html
#   grep -Eci '<form|<button[^>]*>[^<]*(承認する|通った|落ちた|作り直しを頼む)' view.html
# がどちらも 0 を出し、view.txt の「あなたがやること」の欄に
# `daihon approve persona two-machine-dev` と `daihon check done-notify s2-c2 --pass` が出ているかを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for cmd in git textutil daihon grep perl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "SKIP: $cmd が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "$ROOT/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c3.XXXXXX")" || exit 77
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
if [ ! -f view.html ] || [ ! -s view.txt ]; then
  echo "FAIL: view.html か view.txt が無い" >&2
  exit 1
fi

fail=0

# 一致が 0 件のとき grep -c は終了コード 1 を返すので、終了コードではなく出力を見る。
out1="$(grep -Eci 'https?://' view.html 2>&1)"
out1_trim="$(printf '%s' "$out1" | tr -d '[:space:]')"
if [ "$out1_trim" != "0" ]; then
  echo "FAIL: grep -Eci 'https?://' view.html の出力が「${out1}」（0 を期待）" >&2
  fail=1
fi

out2="$(grep -Eci '<form|<button[^>]*>[^<]*(承認する|通った|落ちた|作り直しを頼む)' view.html 2>&1)"
out2_trim="$(printf '%s' "$out2" | tr -d '[:space:]')"
if [ "$out2_trim" != "0" ]; then
  echo "FAIL: 記録のボタンを探す grep の出力が「${out2}」（0 を期待）" >&2
  fail=1
fi

# view.txt の「あなたがやること」の欄（見出しから次のほかの欄の見出しの手前まで）に、
# 2 つのコマンドが出ているか。比べるときは空白と ` を除く。
perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($txt_path) = @ARGV;
  open my $fh, "<:encoding(UTF-8)", $txt_path or die "$txt_path: $!"; local $/; my $txt = <$fh>; close $fh;
  sub norm { my ($s) = @_; $s =~ s/[\s`]+//g; $s }
  my @l = map { norm($_) } split /\n/, $txt;

  my $head = -1;
  for my $i (0..$#l) { if (index($l[$i], "あなたがやること") >= 0) { $head = $i; last } }
  if ($head < 0) { print STDERR "FAIL: view.txt に「あなたがやること」の欄が無い\n"; exit 1 }

  my $is_other = sub {
    my ($s) = @_;
    return $s =~ /^(前回見たとき|前回からの変更|前回からの|進み具合|シナリオ$|シナリオ（|シナリオ\(|承認待ちのペルソナ|承認済みのペルソナ|ペルソナ$|ペルソナ（|ペルソナ\(|見送り（|見送り\(|見送り\d)/;
  };
  my $end = $#l;
  for my $i ($head+1..$#l) { if ($is_other->($l[$i])) { $end = $i - 1; last } }
  my $sec = join("\n", @l[$head..$end]);

  my $fail = 0;
  for my $c ("daihon approve persona two-machine-dev", "daihon check done-notify s2-c2 --pass") {
    my $n = norm($c);
    if (index($sec, $n) < 0) {
      print STDERR "FAIL: view.txt の「あなたがやること」に `$c` が無い\n"; $fail = 1;
    }
  }
  exit $fail;
' view.txt || fail=1

if [ "$fail" -ne 0 ]; then
  exit 1
fi
echo "OK: 外部の URL と記録のボタンを探す grep がどちらも 0 で、「あなたがやること」に daihon approve persona two-machine-dev と daihon check done-notify s2-c2 --pass が出ている"
exit 0
