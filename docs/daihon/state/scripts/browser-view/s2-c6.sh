#!/usr/bin/env bash
# daihon-check: browser-view/s2-c6
# def-hash: sha256:12a1504baaa443addd8feef66df95395af54bdf7bfd0e6638a4eb9d803774ec1
#
# Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、`daihon view --out v0.html --visit-gap 2s`
# で 1 回目の「見た回」を作る。3 秒あけてから、Kantoku の見張りと同じロック（.kantoku/watch/watch.lock）を
# perl でつかんだまま `daihon check done-notify s2-c2 --pass` を打ち、perl が終わるのを待ってから
# `daihon approve persona two-machine-dev` を打って、v1.html を作り、sed でタグを外した v1.txt を読む。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for cmd in git daihon perl jq sed; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "${cmd} が見つからないので実行できない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "Daihon/examples/v2 が無いので実行できない" >&2
  exit 77
fi

d="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s2-c6.XXXXXX")" || exit 77
lockpid=""
cleanup() {
  if [ -n "${lockpid}" ]; then
    kill "${lockpid}" 2>/dev/null
    wait "${lockpid}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

D="${d}/try-view-human"
mkdir -p "${D}" && cp -R "${ROOT}/Daihon/examples/v2/." "${D}" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${D}" || { echo "NG: 写した先に入れない"; exit 1; }

G="git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false"

# 下ごしらえ（1 回目の見た回）
if ! { git init -q && ${G} add -A && ${G} commit -qm base && daihon view --out v0.html --visit-gap 2s; } > prep.log 2>&1; then
  cat prep.log >&2
  echo "NG: 下ごしらえ（git init・commit・daihon view --out v0.html）が失敗した"
  exit 1
fi
sleep 3

# 見張りと同じロックをつかむ（s3-c17 と同じつかみ方）
perl -MFcntl=:flock -e 'mkdir ".kantoku"; mkdir ".kantoku/watch"; open my $f, ">>", ".kantoku/watch/watch.lock" or die; flock($f, LOCK_EX) or die; sleep 6' &
lockpid=$!

# perl がロックをつかむまで待つ
held=0
i=0
while [ "${i}" -lt 50 ]; do
  if [ -f .kantoku/watch/watch.lock ] && ! perl -MFcntl=:flock -e 'open my $f, ">>", ".kantoku/watch/watch.lock" or exit 0; exit(flock($f, LOCK_EX|LOCK_NB) ? 0 : 1)'; then
    held=1
    break
  fi
  sleep 0.1
  i=$((i+1))
done
if [ "${held}" -ne 1 ]; then
  echo "perl が見張りのロックをつかめなかったので実行できない" >&2
  exit 77
fi

if ! daihon check done-notify s2-c2 --pass > check.log 2>&1; then
  cat check.log >&2
  echo "NG: 見張りの最中の daihon check done-notify s2-c2 --pass が失敗した"
  exit 1
fi
if ! kill -0 "${lockpid}" 2>/dev/null; then
  echo "NG: daihon check が終わる前に perl のロックが外れていた（見張りの最中の記録にならない）"
  exit 1
fi

# 起動したときのプロセス番号で perl が終わるのを待つ
wait "${lockpid}"
lockpid=""

if ! daihon approve persona two-machine-dev > approve.log 2>&1; then
  cat approve.log >&2
  echo "NG: daihon approve persona two-machine-dev が失敗した"
  exit 1
fi

if ! { daihon view --out v1.html --visit-gap 2s && sed -e 's/<[^>]*>/ /g' v1.html > v1.txt; } > view.log 2>&1; then
  cat view.log >&2
  echo "NG: daihon view --out v1.html か sed が失敗した"
  exit 1
fi

# 記録が付いた時刻（時と分。時は先頭の 0 を落とした形も許す）
check_at="$(jq -r '.checks["s2-c2"].result.at // empty' daihon/state/scenarios/done-notify.json)"
approve_at="$(jq -r '.personas["two-machine-dev"].at // empty' daihon/state/approvals.json)"
check_hm="$(printf '%s' "${check_at}" | sed -n 's/^[0-9-]*T\([0-9][0-9]:[0-9][0-9]\).*/\1/p')"
approve_hm="$(printf '%s' "${approve_at}" | sed -n 's/^[0-9-]*T\([0-9][0-9]:[0-9][0-9]\).*/\1/p')"
if [ -z "${check_hm}" ] || [ -z "${approve_hm}" ]; then
  echo "NG: 状態のファイルから記録の時刻が読めない（s2-c2: ${check_at:-なし} / two-machine-dev: ${approve_at:-なし}）"
  exit 1
fi

CHECK_HM="${check_hm}" APPROVE_HM="${approve_hm}" perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my (@L, $in);
  while (my $l = <STDIN>) {
    $l =~ s/\r?\n\z//;
    if (!$in && $l =~ /前回見たときからの変更/) { $in = 1; next; }
    last if $in && $l =~ /^\s*進み具合\s*$/;
    push @L, $l if $in;
  }
  if (!$in) { print "NG: v1.txt に「前回見たときからの変更」の欄が無い\n"; exit 1; }
  my $hmre = sub { my ($h, $m) = split /:/, $_[0]; my $h2 = $h; $h2 =~ s/^0(?=\d)//; qr/(?<!\d)(?:\Q$h\E|\Q$h2\E):\Q$m\E(?!\d)/ };
  my $cre = $hmre->($ENV{CHECK_HM});
  my $are = $hmre->($ENV{APPROVE_HM});
  my $mark = qr/エージェントが動いていた/;
  my $human = qr/人の記録/;
  my @fail;

  my @c = grep { /done-notify/ && /s2-c2/ } @L;
  if (@c != 1) {
    push @fail, "done-notify の s2-c2 の記録が 1 件ではない（" . scalar(@c) . " 件）";
  } else {
    my $w = $c[0];
    push @fail, "s2-c2 の記録に「通った」が無い" unless $w =~ /通った/;
    push @fail, "s2-c2 の記録が人の記録として出ていない" unless $w =~ $human;
    push @fail, "s2-c2 の記録に付いた時刻 $ENV{CHECK_HM} が無い" unless $w =~ $cre;
    push @fail, "s2-c2 の記録に、エージェントが動いていたあいだに付いた印が無い" unless $w =~ $mark;
  }

  my @a = grep { /two-machine-dev/ && /承認/ } @L;
  if (@a != 1) {
    push @fail, "two-machine-dev の承認の記録が 1 件ではない（" . scalar(@a) . " 件）";
  } else {
    my $w = $a[0];
    push @fail, "two-machine-dev の承認が人の記録として出ていない" unless $w =~ $human;
    push @fail, "two-machine-dev の承認に付いた時刻 $ENV{APPROVE_HM} が無い" unless $w =~ $are;
    push @fail, "two-machine-dev の承認に、エージェントが動いていたあいだの印が付いている" if $w =~ $mark;
  }

  if (@fail) {
    print STDERR "--- 前回見たときからの変更 ---\n", join("\n", @L), "\n";
    print "NG: " . join(" / ", @fail) . "\n";
    exit 1;
  }
  exit 0;
' < v1.txt || exit 1

echo "OK: 前回見たときからの変更に、s2-c2 の通った（${check_hm}、エージェントの印つき）と two-machine-dev の承認（${approve_hm}）が人の記録として 1 件ずつ出た"
exit 0
