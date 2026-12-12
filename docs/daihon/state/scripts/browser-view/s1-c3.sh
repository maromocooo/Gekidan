#!/usr/bin/env bash
# daihon-check: browser-view/s1-c3
# def-hash: sha256:2ccf0befe3daea45236491b8c166bf807a52a8a7731b5e3f2ee7689893a19dfd
# s1-c1 と同じ下ごしらえで書き出したページ（view.html）に対して
#   grep -Eci 'https?://' view.html
#   grep -Eci '<form|<button[^>]*>[^<]*(承認する|通った|落ちた|作り直しを頼む)' view.html
# がどちらも 0 を出し、sed で文字にした view.txt の「あなたがやること」の欄に
# daihon approve persona two-machine-dev と daihon check done-notify s2-c2 --pass が出ているかを確かめる
set -u

if ! command -v daihon >/dev/null 2>&1; then
  if [ -x "${HOME}/Gekidan/.tools/bin/daihon" ]; then
    PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
  else
    echo "daihon が見つからないので実行できない" >&2
    exit 77
  fi
fi
command -v perl >/dev/null 2>&1 || { echo "perl が無いので実行できない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない" >&2; exit 77; }

ROOT="$(pwd)"
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "NG: Daihon/examples/v2 が無い"; exit 1; }
mkdir -p "${ROOT}/.tmp"
D="$(mktemp -d "${ROOT}/.tmp/try-view.XXXXXX")" || { echo "NG: 一時フォルダが作れない"; exit 1; }
L="$(mktemp "${ROOT}/.tmp/try-view-log.XXXXXX")" || { rm -rf "${D}"; echo "NG: 一時ファイルが作れない"; exit 1; }
trap 'rm -rf "${D}" "${L}"' EXIT

# git の名義が無い環境でも commit できるようにする（あるときはそのまま）
if [ -z "$(git config user.email 2>/dev/null)" ]; then
  export GIT_AUTHOR_NAME="kantoku-verify" GIT_AUTHOR_EMAIL="verify@example.invalid"
  export GIT_COMMITTER_NAME="kantoku-verify" GIT_COMMITTER_EMAIL="verify@example.invalid"
fi

(
  cp -R "${ROOT}/Daihon/examples/v2/." "${D}" && cd "${D}" && git init -q && git add -A && git commit -qm base \
    && daihon view --out view.html && sed -e 's/<[^>]*>/ /g' view.html > view.txt
) > "${L}" 2>&1
code=$?
cat "${L}" 2>/dev/null
if [ "${code}" -ne 0 ]; then
  echo "NG: 下ごしらえのコマンドが終了コード ${code} で終わった（0 ではない）"
  exit 1
fi
[ -f "${D}/view.html" ] || { echo "NG: view.html が無い"; exit 1; }
[ -s "${D}/view.txt" ] || { echo "NG: view.txt が空か無い"; exit 1; }

fail=0

# 一致が 0 件のとき grep -c は終了コード 1 を返すので、終了コードではなく出力を見る
out1="$(cd "${D}" && grep -Eci 'https?://' view.html 2>&1)"
echo "grep https?:// → ${out1}"
if [ "$(printf '%s' "${out1}" | tr -d '[:space:]')" != "0" ]; then
  echo "NG: grep -Eci 'https?://' view.html の出力が「${out1}」で、0 ではない（外部の URL がある）"
  fail=1
fi

out2="$(cd "${D}" && grep -Eci '<form|<button[^>]*>[^<]*(承認する|通った|落ちた|作り直しを頼む)' view.html 2>&1)"
echo "grep 記録のボタン → ${out2}"
if [ "$(printf '%s' "${out2}" | tr -d '[:space:]')" != "0" ]; then
  echo "NG: 記録のボタンを探す grep の出力が「${out2}」で、0 ではない（記録のボタンがある）"
  fail=1
fi

# view.txt の「あなたがやること」の欄（見出しから、次のほかの欄の見出しの手前まで）に 2 つのコマンドが出ているか
cat > "${D}/check.pl" <<'PERL'
use strict;
use warnings;
use utf8;
binmode STDOUT, ':encoding(UTF-8)';

my ($path) = @ARGV;
open my $fh, '<:encoding(UTF-8)', $path or do { print "NG: view.txt が読めない\n"; exit 1; };
my @raw = <$fh>;
close $fh;

my @l;
for my $s (@raw) {
  chomp $s;
  $s =~ s/^\s+|\s+$//g;
  push @l, $s if $s ne '';
}

my $head = -1;
for my $i (0 .. $#l) {
  if (index($l[$i], 'あなたがやること') >= 0) { $head = $i; last; }
}
if ($head < 0) { print "NG: view.txt に「あなたがやること」の欄が無い\n"; exit 1; }

my $end = $#l;
for my $i ($head + 1 .. $#l) {
  if ($l[$i] =~ /^(前回見たときからの変更|前回からの変更|進み具合|シナリオ$|見送り\s*\d|ペルソナ$)/) { $end = $i - 1; last; }
}
my $sec = join("\n", @l[$head .. $end]);
$sec =~ s/[ \t]+/ /g;

my $fail = 0;
for my $c ('daihon approve persona two-machine-dev', 'daihon check done-notify s2-c2 --pass') {
  if (index($sec, $c) < 0) {
    print 'NG: view.txt の「あなたがやること」に「' . $c . '」が出ていない' . "\n";
    $fail = 1;
  }
}
exit $fail;
PERL

perl "${D}/check.pl" "${D}/view.txt" || fail=1

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 外部の URL と記録のボタンを探す grep がどちらも 0 で、「あなたがやること」に daihon approve persona two-machine-dev と daihon check done-notify s2-c2 --pass が出ている"
exit 0
