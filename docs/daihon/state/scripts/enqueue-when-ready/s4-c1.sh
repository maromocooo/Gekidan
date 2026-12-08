#!/usr/bin/env bash
# daihon-check: enqueue-when-ready/s4-c1
# def-hash: sha256:994dd90a3756d18af1a74f3a9195da707edfe245b0e5d9f2c64f066333242bab
# README（英語・日本語）の gekidan status の節に待つ役の説明があり、
# Quick start の最初のコードブロック（scripts/build-tools.sh を含む）が be63a50 と同じで、
# README.md のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

command -v perl >/dev/null 2>&1 || { echo "perl が無いので確かめられない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が無いので確かめられない"; exit 77; }
if ! git cat-file -e "be63a50^{commit}" 2>/dev/null; then
  echo "NG: commit be63a50 が見つからない"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cat > "${d}/lib.pl" <<'PERL'
use strict; use warnings;
binmode STDIN, ':encoding(UTF-8)'; binmode STDOUT, ':encoding(UTF-8)';
my $mode = shift @ARGV;
my @lines = <STDIN>;
if ($mode eq 'block') {
  # scripts/build-tools.sh を含む最初のフェンスのコードブロックの中身
  my ($in, @buf);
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
} elsif ($mode eq 'sections') {
  # `gekidan status` を含む ## 節（下の ### を含む）を、NUL で区切って出す
  my ($in, @sec, @out) = (0);
  my $flush = sub { my $t = join('', @sec); push @out, $t if @sec && $t =~ /gekidan status/; @sec = (); };
  for my $l (@lines) {
    if ($l =~ /^\s*```/) { $in = !$in; push @sec, $l if @sec; next; }
    if (!$in && $l =~ /^## /) { $flush->(); push @sec, $l; next; }
    push @sec, $l if @sec;
  }
  $flush->();
  print join("\0", @out);
  exit(@out ? 0 : 3);
} elsif ($mode eq 'kana') {
  my $in = 0; my $n = 0;
  for my $i (0..$#lines) {
    my $l = $lines[$i];
    if ($l =~ /^\s*```/) { $in = !$in; next; }
    next if $in;
    if ($l =~ /[\p{Hiragana}\p{Katakana}]/) { chomp $l; print(($i+1) . ": " . $l . "\n"); $n++; }
  }
  exit($n ? 1 : 0);
}
PERL

fail=0
for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"; fail=1; continue
  fi

  # 節の中身を確かめる
  if ! perl "${d}/lib.pl" sections < "${f}" > "${d}/sec.bin"; then
    echo "NG: ${f} に gekidan status を含む ## 節が無い"; fail=1
  else
    ok_any=0; missing_report=""
    # NUL 区切りの節ごとに確かめる
    i=0
    while IFS= read -r -d '' sec || [ -n "${sec}" ]; do
      i=$((i+1))
      miss=""
      for k in GEKIDAN_ENQUEUE_POLL GEKIDAN_ENQUEUE_MAX_WAIT enqueue_waiting auto_enqueued review "daihon approve persona"; do
        case "${sec}" in
          *"${k}"*) ;;
          *) miss="${miss} ${k}" ;;
        esac
      done
      if [ -z "${miss}" ]; then ok_any=1; else missing_report="${missing_report} [節${i}:${miss} ]"; fi
      sec=""
    done < "${d}/sec.bin"
    if [ "${ok_any}" -ne 1 ]; then
      echo "NG: ${f} の gekidan status を含む ## 節に足りない語がある:${missing_report}"; fail=1
    fi
  fi

  # Quick start の最初のコードブロックを be63a50 と比べる
  if ! git show "be63a50:${f}" > "${d}/old.md" 2>/dev/null; then
    echo "NG: be63a50 に ${f} が無い"; fail=1; continue
  fi
  if ! perl "${d}/lib.pl" block < "${d}/old.md" > "${d}/old.blk"; then
    echo "NG: be63a50 の ${f} に scripts/build-tools.sh を含むコードブロックが無い"; fail=1; continue
  fi
  if ! perl "${d}/lib.pl" block < "${f}" > "${d}/new.blk"; then
    echo "NG: 今の ${f} に scripts/build-tools.sh を含むコードブロックが無い"; fail=1; continue
  fi
  if ! cmp -s "${d}/old.blk" "${d}/new.blk"; then
    echo "NG: ${f} の scripts/build-tools.sh を含む最初のコードブロックが be63a50 と違う: $(diff "${d}/old.blk" "${d}/new.blk" | tr '\n' ' ' | cut -c1-300)"; fail=1
  fi
done

# README.md のコードブロックの外にひらがな・カタカナが無い
if [ -f README.md ]; then
  if ! perl "${d}/lib.pl" kana < README.md > "${d}/kana.txt"; then
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある: $(head -n 3 "${d}/kana.txt" | tr '\n' ' ' | cut -c1-300)"; fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 2 つの README の gekidan status の節に待つ役の説明があり、Quick start のコードブロックは be63a50 と同じで、README.md のコードブロックの外にかなは無い"
exit 0
