#!/usr/bin/env bash
# daihon-check: browser-view/s1-c15
# def-hash: sha256:f28a9d1be90111003798f7c44ad5b1696218c586c12dde76133325398bc7dcd0
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから view.txt を読み、
#   - 「あなたがやること」に、自動のチェック s2-c1 が落ちている session-handoff の人の確認
#     （「ノート PC で pull してから `sample-cli resume demo` を実行する」もの＝s2-c2）が出ない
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c15.XXXXXX")" || exit 77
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

# 前提: 例の台本で session-handoff の s2-c1（自動）が落ちていて、s2-c2 が「ノート PC で pull してから…」の人の確認であること
SC="daihon/scenarios/session-handoff.md"
ST="daihon/state/scenarios/session-handoff.json"
if [ ! -f "$SC" ] || ! grep -q 's2-c2:.*ノート PC で pull してから' "$SC"; then
  echo "FAIL: 例の $SC に「ノート PC で pull してから」の人の確認 s2-c2 が見つからない" >&2
  exit 1
fi
if [ ! -f "$ST" ] || ! perl -0ne 'exit((/"s2-c1"\s*:\s*\{\s*"result"\s*:\s*\{\s*"state"\s*:\s*"failed"/s) ? 0 : 1)' "$ST"; then
  echo "FAIL: 例の $ST で s2-c1 が落ちた（failed）になっていない" >&2
  exit 1
fi

perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my ($txt_path) = @ARGV;
  open my $fh, "<:encoding(UTF-8)", $txt_path or die "$txt_path: $!";
  local $/; my $all = <$fh>; close $fh;
  sub norm { my ($s) = @_; $s =~ s/[\s`]+//g; $s }

  # 比べるときは各行の空白と ` をすべて除く
  my @l = map { norm($_) } split /\n/, $all;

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
    [norm("ノート PC で pull してから sample-cli resume demo を実行する"), "「ノート PC で pull してから sample-cli resume demo を実行する」確認（session-handoff s2-c2）"],
    [norm("ノート PC で pull してから"), "「ノート PC で pull してから」の確認（session-handoff s2-c2）"],
    [norm("daihon check session-handoff s2-c2"), "session-handoff の s2-c2 を記録するコマンド"],
    [norm("session-handoff · s2-c2"), "session-handoff の s2-c2 の項目"],
  );
  my $fail = 0;
  for my $b (@bad) {
    for my $i (0..$#sec) {
      if (index($sec[$i], $b->[0]) >= 0) {
        print STDERR "FAIL: 「あなたがやること」に $b->[1] が出ている（行 ".($head+$i+1)."「$sec[$i]」）\n";
        $fail = 1; last;
      }
    }
  }
  exit $fail;
' view.txt
txt_rc=$?

if [ "$txt_rc" -ne 0 ]; then
  exit 1
fi
echo "OK: 「あなたがやること」に、s2-c1 が落ちている session-handoff の人の確認（ノート PC で pull してから sample-cli resume demo を実行する）が出ていない"
exit 0
