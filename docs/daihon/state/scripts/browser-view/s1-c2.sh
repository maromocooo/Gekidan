#!/usr/bin/env bash
# daihon-check: browser-view/s1-c2
# def-hash: sha256:04cbda3c1f7fcdbae93378994c42c24e8bf1da7bd87f6ff56c4db00cc5af7d44
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html` → textutil で view.txt）をしてから view.txt を読む。
# 稼働中の 5 本が優先度・ペルソナ・説明・進み具合つきで出て（session-handoff は「止まっている」、
# done-notify は「人の確認待ち」、session-archive は「詳細なし」）、「見送り」の下に
# cloud-sync と session-share-link が理由つきで出るかを確かめる。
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

# view.txt を読んで確かめる。
# HTML の表は textutil でセルごとの行に分かれるので、1 本ぶんの「まとまり」を
# 説明の行から上下に、ほかのシナリオの id・説明・「見送り」の見出しが出る行の手前まで広げて取る。
# 空白の出かたに左右されないよう、比べるときは空白をすべて除く。
perl -CSD -Mutf8 -e '
  use strict; use warnings;
  local $/; my $txt = <STDIN>;
  my @lines = map { (my $n = $_) =~ s/\s+//g; $n } split /\n/, $txt;

  my @active = (
    { id => "session-start",   pri => "P0", per => ["solo-dev"],
      desc => "作業セッションを作り、一覧で確かめる" },
    { id => "session-handoff", pri => "P0", per => ["two-machine-dev"],
      desc => "別のマシン向けにセッションを引き継ぎ、そのマシンで続きから再開する", st => "止まっている" },
    { id => "session-archive", pri => "P3", per => ["solo-dev", "two-machine-dev"],
      desc => "終わったセッションを片づけて、一覧を短く保つ", st => "詳細なし" },
    { id => "done-notify",     pri => "P1", per => ["solo-dev"],
      desc => "長い作業が終わったら、デスクトップの通知で知る", st => "人の確認待ち" },
    { id => "hotkey-resume",   pri => "P2", per => ["solo-dev"],
      desc => "キーボードショートカット1つで、直前のセッションの状態を呼び出す" },
  );
  my @declined = (
    { id => "cloud-sync",
      reason => "アカウントの登録と外部サービスへの送信が要り、spec.mdの制約に反する。2台のあいだはsession-handoffで足りる" },
    { id => "session-share-link",
      reason => "どのペルソナも他の人と作業を分けない。使う人が出てきたらペルソナから足す" },
  );
  my @progress = ("詳細なし", "未検証", "作業中", "人の確認待ち", "通った", "止まっている");
  my $fail = 0;

  # 他のシナリオの id を含む行か（依存の書き添えは除く）
  my $has_other_id = sub {
    my ($line, $self) = @_;
    for my $o (@active, @declined) {
      next if $o->{id} eq $self;
      my $pos = index($line, $o->{id});
      while ($pos >= 0) {
        my $before = substr($line, 0, $pos);
        return 1 unless $before =~ /(依存|after|待ち|あと)[:：]?\S{0,3}$/i;
        $pos = index($line, $o->{id}, $pos + 1);
      }
    }
    return 0;
  };
  my $is_stop = sub {
    my ($line, $x) = @_;
    return 1 if $line =~ /^見送り/;
    for my $o (@active) {
      next if $o->{id} eq $x->{id};
      return 1 if index($line, $o->{desc}) >= 0;
    }
    return $has_other_id->($line, $x->{id});
  };

  for my $x (@active) {
    my $ok = 0; my $why = "説明「$x->{desc}」が無い";
    for my $i (0 .. $#lines) {
      next if index($lines[$i], $x->{desc}) < 0;
      my ($lo, $hi) = ($i, $i);
      while ($lo > 0 && $i - $lo < 12 && !$is_stop->($lines[$lo - 1], $x)) { $lo-- }
      while ($hi < $#lines && $hi - $i < 12 && !$is_stop->($lines[$hi + 1], $x)) { $hi++ }
      my $w = join("\n", @lines[$lo .. $hi]);
      my @miss;
      push @miss, "id" if index($w, $x->{id}) < 0;
      push @miss, "優先度 $x->{pri}" unless $w =~ /(?<![A-Za-z0-9])\Q$x->{pri}\E(?![0-9])/;
      for my $p (@{ $x->{per} }) { push @miss, "ペルソナ $p" if index($w, $p) < 0 }
      if (defined $x->{st}) {
        push @miss, "進み具合「$x->{st}」" if index($w, $x->{st}) < 0;
      } else {
        my $any = ($w =~ m{\d+/\d+}) ? 1 : 0;
        for my $l (@progress) { $any = 1 if index($w, $l) >= 0 }
        push @miss, "進み具合" unless $any;
      }
      if (!@miss) { $ok = 1; last }
      $why = "説明の行のまわりに " . join("・", @miss) . " が無い";
    }
    if ($ok) {
      print "OK: $x->{id}（$x->{pri}・" . join(" ", map { "\@$_" } @{ $x->{per} }) . "・説明・" . ($x->{st} // "進み具合") . "）\n";
    } else {
      print STDERR "FAIL: 稼働中の $x->{id}: $why\n"; $fail = 1;
    }
  }

  my @heads = grep { $lines[$_] =~ /^見送り/ } 0 .. $#lines;
  if (!@heads) {
    print STDERR "FAIL: 「見送り」の見出しが無い\n"; $fail = 1;
  } else {
    for my $d (@declined) {
      my $ok = 0;
      HEAD: for my $h (@heads) {
        for my $j ($h + 1 .. $#lines) {
          next if index($lines[$j], $d->{id}) < 0;
          my ($lo, $hi) = ($j, $j);
          while ($lo - 1 > $h && $j - $lo < 3) { $lo-- }
          while ($hi < $#lines && $hi - $j < 6) {
            my $next = $lines[$hi + 1];
            last if grep { $_->{id} ne $d->{id} && index($next, $_->{id}) >= 0 && index($next, $_->{id} . "で足りる") < 0 } @declined;
            $hi++;
          }
          my $w = join("", @lines[$lo .. $hi]);
          if (index($w, $d->{reason}) >= 0) { $ok = 1; last HEAD }
        }
      }
      if ($ok) { print "OK: 見送りの下に $d->{id}（理由つき）\n" }
      else { print STDERR "FAIL: 「見送り」の下に $d->{id} とその理由が見つからない\n"; $fail = 1 }
    }
  }
  exit($fail ? 1 : 0);
' < view.txt
if [ $? -ne 0 ]; then
  echo "FAIL: view.txt に期待どおりの並びが見つからない" >&2
  exit 1
fi

echo "OK: 稼働中の 5 本が優先度・ペルソナ・説明・進み具合つきで出て、見送りの下に cloud-sync と session-share-link が理由つきで出る"
exit 0
