#!/usr/bin/env bash
# daihon-check: project-no-enqueue/s4-c1
# def-hash: sha256:8ac202bb0a55d37d4143c645c487d5f2c19919d38ecab11fd82672b0a21eb0e3
# gekidan --help と gekidan project --help に project set と --enqueue を含む行があり、
# 2 つの README に gekidan project set・--enqueue・now・review・default・config.json・not_enqueued と、
# プロジェクトの設定が config.json より先に効くことが書いてあり、Quick start の最初のコードブロック
# （scripts/build-tools.sh を含む）が 896c60b と同じで、README.md のコードブロックの外にかなが無いことを確かめる。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。日本語の語は grep -F（UTF-8 の並びどうし）か、
# use utf8 と入力の UTF-8 読みをそろえた perl で当てる。
set -u

for c in perl git cargo grep cmp; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done
if ! git cat-file -e "896c60b^{commit}" 2>/dev/null; then
  echo "NG: commit 896c60b が見つからない"
  exit 1
fi

ROOT="$(pwd)"
d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
D="${d}"

fail=0

# 準備 G のうち gekidan のビルドまで（置き場は自分用の .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
if ! scripts/build-gekidan.sh > "${d}/build.log" 2>&1; then
  tail -n 5 "${d}/build.log"
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: .tmp/gekidan-target に gekidan ができていない"
  exit 1
fi

# 使い方の表示
"${G}" --help > "${D}/help.txt" 2>"${D}/help.err"
"${G}" project --help > "${D}/phelp.txt" 2>"${D}/phelp.err"
for h in help.txt phelp.txt; do
  if ! grep -F -- 'project set' "${D}/${h}" | grep -qF -- '--enqueue'; then
    echo "NG: ${h} に project set と --enqueue を含む行が無い"
    fail=1
  fi
done

cat > "${d}/lib.pl" <<'PERL'
use strict; use warnings; use utf8;
binmode STDIN, ':encoding(UTF-8)'; binmode STDOUT, ':encoding(UTF-8)';
my $mode = shift @ARGV;
my @lines = <STDIN>;
if ($mode eq 'block') {
  # scripts/build-tools.sh を含む最初のフェンスのコードブロックの中身
  my ($in, @buf) = (0);
  for my $l (@lines) {
    if ($l =~ /^\s*```/) {
      if ($in) {
        if (grep { /scripts\/build-tools\.sh/ } @buf) { print @buf; exit 0; }
        $in = 0; @buf = ();
      } else { $in = 1; @buf = (); }
      next;
    }
    push @buf, $l if $in;
  }
  exit 3;
} elsif ($mode eq 'prec-en') {
  # config.json とプロジェクトの設定を含み、プロジェクトの設定が先に効くことを英語で言う行
  for my $l (@lines) {
    next unless $l =~ /config\.json/ && $l =~ /(project set|project(-level)? (setting|value|enqueue)|project's (setting|value|enqueue)|per[- ]project|setting of the project)/i;
    if ($l =~ /(precedence|overrid|over the|over `?config|before|first|wins|priority|ahead of|instead of|comes? (first|before)|then `?config)/i) { print $l; exit 0; }
  }
  exit 3;
} elsif ($mode eq 'kana') {
  # grep -nP '[\x{3040}-\x{30FF}]' をコードブロックの外の行に当てる（文字として読む）
  my $in = 0; my $n = 0;
  for my $i (0..$#lines) {
    my $l = $lines[$i];
    if ($l =~ /^\s*```/) { $in = !$in; next; }
    next if $in;
    if ($l =~ /[\x{3040}-\x{30FF}]/) { chomp $l; print(($i+1) . ":" . $l . "\n"); $n++; }
  }
  exit($n ? 1 : 0);
}
exit 4;
PERL

for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"; fail=1; continue
  fi

  # 語がある
  miss=""
  for k in "gekidan project set" "--enqueue" "now" "review" "default" "config.json" "not_enqueued"; do
    grep -qF -- "${k}" "${f}" || miss="${miss} ${k}"
  done
  if [ -n "${miss}" ]; then
    echo "NG: ${f} に無い語がある:${miss}"; fail=1
  fi

  # プロジェクトの設定が config.json より先に効くこと
  if [ "${f}" = README.md ]; then
    if ! perl "${d}/lib.pl" prec-en < "${f}" > /dev/null; then
      echo "NG: README.md に、プロジェクトの設定が config.json より先に効くことが英語で書いていない"; fail=1
    fi
  else
    if ! grep -F -- 'config.json' "${f}" | grep -F -- 'プロジェクトの設定' | grep -qF -- '先に効'; then
      echo "NG: README.ja.md に、config.json と「プロジェクトの設定」と「先に効」を同じ行に含む行が無い"; fail=1
    fi
  fi

  # Quick start の最初のコードブロックを 896c60b と比べる
  if ! git show "896c60b:${f}" > "${d}/old.md" 2>/dev/null; then
    echo "NG: 896c60b に ${f} が無い"; fail=1; continue
  fi
  if ! perl "${d}/lib.pl" block < "${d}/old.md" > "${d}/old.blk"; then
    echo "NG: 896c60b の ${f} に scripts/build-tools.sh を含むコードブロックが無い"; fail=1; continue
  fi
  if ! perl "${d}/lib.pl" block < "${f}" > "${d}/new.blk"; then
    echo "NG: 今の ${f} に scripts/build-tools.sh を含むコードブロックが無い"; fail=1; continue
  fi
  if ! cmp -s "${d}/old.blk" "${d}/new.blk"; then
    echo "NG: ${f} の scripts/build-tools.sh を含む最初のコードブロックが 896c60b と違う"; fail=1
  fi
done

# README.md のコードブロックの外にひらがな・カタカナが無い
if [ -f README.md ]; then
  perl "${d}/lib.pl" kana < README.md > "${d}/kana.txt"
  rc=$?
  if [ "${rc}" -eq 1 ]; then
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある: $(head -n 3 "${d}/kana.txt" | tr '\n' ' ' | cut -c1-300)"; fail=1
  elif [ "${rc}" -ne 0 ]; then
    echo "NG: README.md のかなの検査が終了コード ${rc} で失敗した"; fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 2 つの使い方の表示に project set と --enqueue があり、2 つの README に gekidan project set の説明と効く順があり、Quick start のコードブロックは 896c60b と同じで、README.md のコードブロックの外にかなは無い"
exit 0
