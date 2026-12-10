#!/usr/bin/env bash
# daihon-check: stuck-cause-repeat/s3-c1
# def-hash: sha256:a47519c8c27d4691894134c40ebed68d9fde0db112184a64ec376b7e2f2d60f2
# Kantoku の README（英語と日本語）の `kantoku investigate` の節に --counts と
# 同じ種類の説明があり、英語の README のコードブロックの外にかなが無いことを確かめる。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 節ごとに分ける: コードブロックの外の `## ` か `### ` の見出しから、次の同じ種類の見出しの手前まで。
# `kantoku investigate` を含む節だけを、NUL 区切りで書き出す。
split_sections() {
  perl -CSD -e '
    local $/; my $t = <STDIN>;
    my @lines = split /\n/, $t, -1;
    my $in = 0; my @secs; my $cur = "";
    for my $l (@lines) {
      if ($l =~ /^[ \t]*```/) { $in = !$in; $cur .= "$l\n"; next; }
      if (!$in && $l =~ /^#{2,3} /) { push @secs, $cur; $cur = ""; }
      $cur .= "$l\n";
    }
    push @secs, $cur;
    for my $s (@secs) { print $s, "\0" if index($s, "kantoku investigate") >= 0; }
  '
}

split_sections < "${en}" > "${d}/en.sec"
split_sections < "${ja}" > "${d}/ja.sec"

# 節の中に、ある文字列（大文字小文字を問わないかどうかを選ぶ）があるか
has_in_section() {
  # $1: 節のファイル, $2: 探す文字列, $3: i なら大文字小文字を問わない
  NEEDLE="$2" CI="$3" perl -CSD -e '
    local $/ = "\0"; my $n = $ENV{NEEDLE}; utf8::decode($n); my $ci = $ENV{CI} eq "i"; my $ok = 0;
    while (my $s = <STDIN>) {
      if ($ci) { $ok = 1 if index(lc $s, lc $n) >= 0; }
      else { $ok = 1 if index($s, $n) >= 0; }
    }
    exit($ok ? 0 : 1);
  ' < "$1"
}

fail=0

if [ ! -s "${d}/en.sec" ]; then
  echo "NG: ${en} に kantoku investigate を含む節が無い"
  fail=1
else
  if ! has_in_section "${d}/en.sec" "--counts" ""; then
    echo "NG: ${en} の kantoku investigate を含む節に --counts が無い"
    fail=1
  fi
  if ! has_in_section "${d}/en.sec" "same kind" "i"; then
    echo "NG: ${en} の kantoku investigate を含む節に same kind が無い"
    fail=1
  fi
fi

if [ ! -s "${d}/ja.sec" ]; then
  echo "NG: ${ja} に kantoku investigate を含む節が無い"
  fail=1
else
  if ! has_in_section "${d}/ja.sec" "--counts" ""; then
    echo "NG: ${ja} の kantoku investigate を含む節に --counts が無い"
    fail=1
  fi
  if ! has_in_section "${d}/ja.sec" "同じ種類" ""; then
    echo "NG: ${ja} の kantoku investigate を含む節に「同じ種類」が無い"
    fail=1
  fi
fi

# 英語の README のコードブロックの外のひらがな・カタカナ（半角カタカナも含む）
perl -CSD -ne '
  BEGIN { $in = 0 }
  if (/^[ \t]*```/) { $in = !$in; next; }
  next if $in;
  print "$.: $_" if /[\x{3041}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/;
' < "${en}" > "${d}/kana.txt"
if [ -s "${d}/kana.txt" ]; then
  first="$(head -n 1 "${d}/kana.txt" | cut -c 1-120)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 両方の README の kantoku investigate の節に --counts と同じ種類の説明があり、英語の README のコードブロックの外にかなが無い"
exit 0
