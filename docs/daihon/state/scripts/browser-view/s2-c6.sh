#!/usr/bin/env bash
# daihon-check: browser-view/s2-c6
# def-hash: sha256:a9907aaa14d1e2fd6f769249040855fdda9d983a4ecc91742e2c24d3007ce6e3
#
# Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、`daihon view --out v0.html --visit-gap 2s`
# で 1 回目の「見た回」を作る。3 秒あけてから、Kantoku の見張りと同じロック（.kantoku/watch/watch.lock）を
# perl でつかんだまま `daihon check done-notify s2-c2 --pass` を打ち、perl が終わるのを待ってから
# `daihon approve persona two-machine-dev` を打って、v1.html を作り直す。
# v1.txt の「前回見たときからの変更」に、人の記録として done-notify の s2-c2 の「通った」と two-machine-dev の承認が
# 付いた時刻（時と分）とともに 1 件ずつ出て、s2-c2 の記録にだけエージェントが動いていたあいだの印が付くかを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for cmd in git textutil daihon perl jq; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "SKIP: ${cmd} が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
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

cp -R "${ROOT}/Daihon/examples/v2" "${d}/try-view-human" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "${d}/try-view-human" || exit 1

G="git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false"

# 下ごしらえ（1 回目の見た回）
(
  git init -q &&
  ${G} add -A &&
  ${G} commit -qm base &&
  daihon view --out v0.html --visit-gap 2s
) > prep.log 2>&1
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（git と daihon view --out v0.html）の終了コードが ${rc}" >&2
  cat prep.log >&2
  exit 1
fi
sleep 3

# 見張りと同じロックをつかむ（s3-c17 と同じつかみ方）
perl -MFcntl=:flock -e 'mkdir ".kantoku"; mkdir ".kantoku/watch"; open my $f, ">>", ".kantoku/watch/watch.lock" or die; flock($f, LOCK_EX) or die; sleep 6' &
lockpid=$!

# perl がロックをつかむまで待つ（つかめていないうちに記録しない）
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
  echo "SKIP: perl が見張りのロックをつかめなかった" >&2
  exit 77
fi

daihon check done-notify s2-c2 --pass > check.log 2>&1
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 見張りの最中の daihon check done-notify s2-c2 --pass の終了コードが ${rc}" >&2
  cat check.log >&2
  exit 1
fi
if ! kill -0 "${lockpid}" 2>/dev/null; then
  echo "FAIL: daihon check が終わる前に perl のロックが外れていた（見張りの最中の記録にならない）" >&2
  exit 1
fi

# 起動したときのプロセス番号で perl が終わるのを待つ
wait "${lockpid}"
lockpid=""

daihon approve persona two-machine-dev > approve.log 2>&1
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: daihon approve persona two-machine-dev の終了コードが ${rc}" >&2
  cat approve.log >&2
  exit 1
fi

(
  daihon view --out v1.html --visit-gap 2s &&
  textutil -convert txt -stdout v1.html > v1.txt
) > view.log 2>&1
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: daihon view --out v1.html と textutil の終了コードが ${rc}" >&2
  cat view.log >&2
  exit 1
fi

# 記録が付いた時刻（時と分）
check_at="$(jq -r '.checks["s2-c2"].result.at // empty' daihon/state/scenarios/done-notify.json)"
approve_at="$(jq -r '.personas["two-machine-dev"].at // empty' daihon/state/approvals.json)"
check_hm="$(printf '%s' "${check_at}" | sed -n 's/^[0-9-]*T\([0-9][0-9]:[0-9][0-9]\).*/\1/p')"
approve_hm="$(printf '%s' "${approve_at}" | sed -n 's/^[0-9-]*T\([0-9][0-9]:[0-9][0-9]\).*/\1/p')"
if [ -z "${check_hm}" ] || [ -z "${approve_hm}" ]; then
  echo "FAIL: 状態のファイルから記録の時刻が読めない（s2-c2: ${check_at:-なし} / two-machine-dev: ${approve_at:-なし}）" >&2
  exit 1
fi

# 「前回見たときからの変更」の欄を確かめる
CHECK_HM="${check_hm}" APPROVE_HM="${approve_hm}" perl -CSD -Mutf8 -e '
  use strict; use warnings;
  my @all = map { s/\r?\n\z//r } <STDIN>;
  my (@L, $in);
  for (@all) {
    if (/^前回見たときからの変更/) { $in = 1; next; }
    last if $in && /^進み具合/;
    push @L, $_ if $in;
  }
  my @fail;
  if (!$in) { print STDERR "FAIL: v1.txt に「前回見たときからの変更」の欄が無い\n"; exit 1; }
  my $chm = $ENV{CHECK_HM}; my $ahm = $ENV{APPROVE_HM};
  my $mark = qr/エージェント|見張り|修正ループ/;
  my $human = qr/人の|あなた/;
  my $win = sub { my ($i, $a, $b) = @_; my $lo = $i - $a < 0 ? 0 : $i - $a; my $hi = $i + $b > $#L ? $#L : $i + $b; join("\n", @L[$lo .. $hi]); };

  # done-notify の s2-c2
  my @ci = grep { $L[$_] =~ /s2-c2/ && $win->($_, 1, 2) =~ /done-notify/ } 0 .. $#L;
  if (@ci != 1) {
    push @fail, "done-notify の s2-c2 の記録が 1 件ではない（" . scalar(@ci) . " 件）";
  } else {
    my $w = $win->($ci[0], 1, 2);
    push @fail, "s2-c2 の記録に「通った」が無い" unless $w =~ /通った/;
    push @fail, "s2-c2 の記録に付いた時刻 ${chm} が無い" unless index($w, $chm) >= 0;
    push @fail, "s2-c2 の記録が人の記録として出ていない" unless $w =~ $human;
    push @fail, "s2-c2 の記録に、エージェントが動いていたあいだに付いた印が無い" unless $win->($ci[0], 0, 1) =~ $mark;
  }

  # two-machine-dev の承認
  my @ai = grep { $L[$_] =~ /two-machine-dev/ && $win->($_, 1, 2) =~ /承認/ } 0 .. $#L;
  if (@ai != 1) {
    push @fail, "two-machine-dev の承認の記録が 1 件ではない（" . scalar(@ai) . " 件）";
  } else {
    my $w = $win->($ai[0], 1, 2);
    push @fail, "two-machine-dev の承認に付いた時刻 ${ahm} が無い" unless index($w, $ahm) >= 0;
    push @fail, "two-machine-dev の承認が人の記録として出ていない" unless $w =~ $human;
    push @fail, "two-machine-dev の承認に、エージェントが動いていたあいだの印が付いている" if $L[$ai[0]] =~ $mark;
  }

  if (@fail) {
    print STDERR "FAIL: $_\n" for @fail;
    print STDERR "--- 前回見たときからの変更 ---\n", join("\n", @L), "\n";
    exit 1;
  }
  exit 0;
' < v1.txt
rc=$?
if [ "${rc}" -ne 0 ]; then
  exit 1
fi

echo "OK: 前回見たときからの変更に、s2-c2 の通った（${check_hm}、エージェントの印つき）と two-machine-dev の承認（${approve_hm}）が 1 件ずつ出た"
exit 0
