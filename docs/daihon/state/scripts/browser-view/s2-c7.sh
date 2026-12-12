#!/usr/bin/env bash
# daihon-check: browser-view/s2-c7
# def-hash: sha256:eeef23f515e3c276c6eeaf31c0e13b642fd9c948cc50480fa6783495d0717bf9
#
# Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、`daihon view --out v0.html --visit-gap 2s`
# で 1 回目の「見た回」を作る。3 秒あけてから、開発役が動き出したら人として `daihon check done-notify s2-c2 --pass`
# を打つ係を裏で動かし、人が記録し終えるまで待つだけの偽の開発役で `kantoku fix` を回す。修正ループが終わってから
# `daihon approve persona two-machine-dev` を打って v1.html を作り、sed でタグを外した v1.txt の
# 「前回見たときからの変更」を読む。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
SAMPLE_DIR="${ROOT}/Daihon/examples/sample-project"

for cmd in git daihon kantoku perl jq sed; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "${cmd} が見つからないので実行できない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${SAMPLE_DIR}" ]; then
  echo "Daihon/examples/v2 か Daihon/examples/sample-project が無いので実行できない" >&2
  exit 77
fi

d="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s2-c7.XXXXXX")" || exit 77
recpid=""
cleanup() {
  if [ -n "${recpid}" ]; then
    kill "${recpid}" 2>/dev/null
    wait "${recpid}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

export GIT_AUTHOR_NAME=kantoku GIT_AUTHOR_EMAIL=kantoku@example.invalid
export GIT_COMMITTER_NAME=kantoku GIT_COMMITTER_EMAIL=kantoku@example.invalid

D="${d}/try-view-fix"
W="${d}/try-view-fix-worker"
mkdir -p "${D}" "${W}" && cp -R "${ROOT}/Daihon/examples/v2/." "${D}" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${D}" || { echo "NG: 写した先に入れない"; exit 1; }

# 下ごしらえ（1 回目の見た回）
if ! { git init -q && git -c commit.gpgsign=false add -A && git -c commit.gpgsign=false commit -qm base && daihon view --out v0.html --visit-gap 2s; } > "${d}/prep.log" 2>&1; then
  cat "${d}/prep.log" >&2
  echo "NG: 下ごしらえ（git init・commit・daihon view --out v0.html）が失敗した"
  exit 1
fi
sleep 3

# 開発役が動き出したら人として記録する係（修正ループの外）
(i=0; while [ ! -f worker-started ] && [ "${i}" -lt 60 ]; do sleep 1; i=$((i+1)); done; daihon check done-notify s2-c2 --pass > human-check.log 2>&1; echo "$?" > human-check.rc; touch human-recorded) &
recpid=$!

# 人が記録し終えるまで待つだけの偽の開発役
printf '%s\n' 'touch worker-started' 'i=0; while [ ! -f human-recorded ] && [ "${i}" -lt 30 ]; do sleep 1; i=$((i+1)); done' > "${W}/worker.sh"

SAMPLE_CLI_FULL=1 PATH="${SAMPLE_DIR}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh ${W}/worker.sh" > "${d}/fix.log" 2>&1
fixrc=$?

if [ ! -f worker-started ]; then
  cat "${d}/fix.log" >&2
  echo "NG: 修正ループで開発役が動き出さなかった（kantoku fix の終了コード ${fixrc}）"
  exit 1
fi

# 起動したときのプロセス番号で、記録する係が終わるのを待つ
wait "${recpid}"
recpid=""
if [ ! -f human-recorded ] || [ "$(cat human-check.rc 2>/dev/null)" != "0" ]; then
  cat human-check.log >&2
  echo "NG: 開発役が動いているあいだの daihon check done-notify s2-c2 --pass が失敗した"
  exit 1
fi

if ! daihon approve persona two-machine-dev > "${d}/approve.log" 2>&1; then
  cat "${d}/approve.log" >&2
  echo "NG: daihon approve persona two-machine-dev が失敗した"
  exit 1
fi

if ! { daihon view --out v1.html --visit-gap 2s && sed -e 's/<[^>]*>/ /g' v1.html > v1.txt; } > "${d}/view.log" 2>&1; then
  cat "${d}/view.log" >&2
  echo "NG: daihon view --out v1.html か sed が失敗した"
  exit 1
fi

# 記録が付いた時刻（時と分）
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
