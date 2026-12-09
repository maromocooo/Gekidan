#!/usr/bin/env bash
# daihon-check: fix-unplaced-not-failed/s4-c1
# def-hash: sha256:a45dd3065e4fb6cf1af89fe374998289defefce9c307eb2c4b84b40de8028f4a
# Kantoku の README（英語・日本語）の kantoku auto-fix の節に、置かれなかった回の数え方が書いてあるかを確かめる。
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

# 節を切り出す: "## " か "### " の見出しから、同じか上の階層の次の見出しの手前まで。
# コードブロック（``` か ~~~）の中の行は見出しとみなさない。
# kantoku auto-fix を含む節だけを、1 節 1 ファイルで書き出す。
split_sections() {
  perl -CSD -e '
    use strict; use warnings;
    my ($file, $outdir) = @ARGV;
    open(my $fh, "<:encoding(UTF-8)", $file) or die "open: $!";
    my @lines = <$fh>; close $fh;
    my @heads;  # [index, level]
    my $fence = 0;
    for my $i (0..$#lines) {
      my $l = $lines[$i];
      if ($l =~ /^\s{0,3}(```|~~~)/) { $fence = !$fence; next; }
      next if $fence;
      if ($l =~ /^(#{1,6}) /) { push @heads, [$i, length($1)]; }
    }
    my $n = 0;
    for my $h (0..$#heads) {
      my ($start, $lv) = @{$heads[$h]};
      next unless $lv == 2 || $lv == 3;
      my $end = scalar(@lines);
      for my $k ($h+1..$#heads) {
        if ($heads[$k][1] <= $lv) { $end = $heads[$k][0]; last; }
      }
      my $text = join("", @lines[$start..$end-1]);
      next unless index($text, "kantoku auto-fix") >= 0;
      $n++;
      open(my $o, ">:encoding(UTF-8)", "$outdir/sec$n.md") or die "write: $!";
      print $o $text; close $o;
    }
  ' "$1" "$2"
}

mkdir -p "${d}/en" "${d}/ja"
split_sections "${en}" "${d}/en" || { echo "NG: ${en} を読めない"; exit 1; }
split_sections "${ja}" "${d}/ja" || { echo "NG: ${ja} を読めない"; exit 1; }

# 英語: kantoku auto-fix を含む節のどれかに count_unplaced・script_unplaced・not counted がそろう
en_ok=0
en_any=0
en_missing=""
for s in "${d}"/en/sec*.md; do
  [ -f "${s}" ] || continue
  en_any=1
  miss=""
  grep -qF 'count_unplaced' "${s}" || miss="${miss} count_unplaced"
  grep -qF 'script_unplaced' "${s}" || miss="${miss} script_unplaced"
  grep -qi 'not counted' "${s}" || miss="${miss} not-counted"
  if [ -z "${miss}" ]; then en_ok=1; break; fi
  en_missing="${miss}"
done

# 日本語: kantoku auto-fix を含む節のどれかに count_unplaced・script_unplaced、
# 置かれなかった回を既定で数えないこと、仕分けを待つことがそろう
ja_ok=0
ja_any=0
ja_missing=""
for s in "${d}"/ja/sec*.md; do
  [ -f "${s}" ] || continue
  ja_any=1
  miss=""
  grep -qF 'count_unplaced' "${s}" || miss="${miss} count_unplaced"
  grep -qF 'script_unplaced' "${s}" || miss="${miss} script_unplaced"
  grep -qF '置かれなかった' "${s}" || miss="${miss} 置かれなかった"
  grep -F '既定' "${s}" | grep -qE '数えず|数えない|数えません|数に入れず|数に入れない|数に入れません' || miss="${miss} 既定で数えない"
  grep -F '仕分け' "${s}" | grep -qF '待' || miss="${miss} 仕分けを待つ"
  if [ -z "${miss}" ]; then ja_ok=1; break; fi
  ja_missing="${miss}"
done

# 英語の README のコードブロックの外にひらがな・カタカナが無い
kana="$(perl -CSD -ne '
  BEGIN { $f = 0 }
  if (/^\s{0,3}(```|~~~)/) { $f = !$f; next }
  next if $f;
  if (/[\x{3040}-\x{309F}\x{30A0}-\x{30FF}]/) { chomp; print "$.: $_\n"; }
' "${en}")"

rc=0
if [ "${en_any}" -eq 0 ]; then
  echo "NG: ${en} に kantoku auto-fix を含む節が無い"; rc=1
elif [ "${en_ok}" -ne 1 ]; then
  echo "NG: ${en} の kantoku auto-fix を含む節に足りないもの:${en_missing}"; rc=1
fi
if [ "${ja_any}" -eq 0 ]; then
  echo "NG: ${ja} に kantoku auto-fix を含む節が無い"; rc=1
elif [ "${ja_ok}" -ne 1 ]; then
  echo "NG: ${ja} の kantoku auto-fix を含む節に足りないもの:${ja_missing}"; rc=1
fi
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1 | cut -c1-120)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"; rc=1
fi
exit "${rc}"
