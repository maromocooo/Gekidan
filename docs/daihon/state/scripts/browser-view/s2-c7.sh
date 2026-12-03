#!/usr/bin/env bash
# daihon-check: browser-view/s2-c7
# def-hash: sha256:b638e5585f3400888df8e0b81d3597615bbf5fe87dbe6ebf3c5ca08b63cd04f4
#
# Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、`daihon view --out v0.html --visit-gap 2s`
# で 1 回目の「見た回」を作る。3 秒あけてから、開発役が動き出したら人として `daihon check done-notify s2-c2 --pass`
# を打つ係を裏で動かし、人が記録し終えるまで待つだけの偽の開発役で `kantoku fix` を回す。修正ループが終わってから
# `daihon approve persona two-machine-dev` を打って v1.html を作り直し、v1.txt の「前回見たときからの変更」に
# 人の記録として s2-c2 の「通った」と two-machine-dev の承認が、付いた時刻（時と分）とともに 1 件ずつ出て、
# s2-c2 の記録にだけエージェントが動いていたあいだの印が付くかを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
SAMPLE_DIR="${ROOT}/Daihon/examples/sample-project"

for cmd in git textutil daihon kantoku perl jq; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "SKIP: ${cmd} が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${SAMPLE_DIR}" ]; then
  echo "SKIP: Daihon/examples/v2 か Daihon/examples/sample-project が無い" >&2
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

cp -R "${ROOT}/Daihon/examples/v2" "${d}/try-view-fix" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "${d}/try-view-fix" || exit 1

# 下ごしらえ（1 回目の見た回）
(
  git init -q &&
  git -c commit.gpgsign=false add -A &&
  git -c commit.gpgsign=false commit -qm base &&
  daihon view --out v0.html --visit-gap 2s
) > prep.log 2>&1
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（git と daihon view --out v0.html）の終了コードが ${rc}" >&2
  cat prep.log >&2
  exit 1
fi
sleep 3

# 開発役が動き出したら人として記録する係（修正ループの外）
(i=0; while [ ! -f worker-started ] && [ "${i}" -lt 60 ]; do sleep 1; i=$((i+1)); done; daihon check done-notify s2-c2 --pass > human-check.log 2>&1; echo "$?" > human-check.rc; touch human-recorded) &
recpid=$!

# 人が記録し終えるまで待つだけの偽の開発役
worker="${d}/try-view-fix-worker.sh"
printf '%s\n' 'touch worker-started' 'i=0; while [ ! -f human-recorded ] && [ "${i}" -lt 30 ]; do sleep 1; i=$((i+1)); done' > "${worker}"

SAMPLE_CLI_FULL=1 PATH="${SAMPLE_DIR}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh ${worker}" > fix.log 2>&1
fixrc=$?

if [ ! -f worker-started ]; then
  echo "FAIL: 修正ループで開発役が動き出さなかった（kantoku fix の終了コード ${fixrc}）" >&2
  cat fix.log >&2
  exit 1
fi
# 起動したときのプロセス番号で、記録する係が終わるのを待つ
wait "${recpid}"
recpid=""
if [ ! -f human-recorded ] || [ "$(cat human-check.rc 2>/dev/null)" != "0" ]; then
  echo "FAIL: 開発役が動いているあいだの daihon check done-notify s2-c2 --pass がうまくいかなかった" >&2
  cat human-check.log >&2
  exit 1
fi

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
