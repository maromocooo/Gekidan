#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s5-c1
# def-hash: sha256:bf850ae7c6d012ddf2add7c9cd814cef78c36db28e8dc410984d88db0fd438b9
# Kantoku の README（英語・日本語）に kantoku auto-fix の節があり、決まった語がそろっていて、
# 英語の README のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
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

# `## ` か `### ` の見出しで区切った節のうち、`kantoku auto-fix` を含み、
# 求める語がすべてそろう節があるかを調べる。コードブロックの中の `# ` 行は見出しとみなさない。
# 引数: ファイル 求める語...
# 出力: 見つかれば "OK"、無ければ "MISSING <足りない語の一覧>"（いちばん近い節のもの）か "NOSECTION"
check_section() {
  perl -CSDA -e '
    my ($file, @need) = @ARGV;
    open(my $fh, "<:encoding(UTF-8)", $file) or die "open: $!";
    my @secs; my $cur = undef; my $fence = 0;
    while (my $line = <$fh>) {
      if ($line =~ /^\s*(```|~~~)/) { $fence = !$fence; $cur .= $line if defined $cur; next; }
      if (!$fence && $line =~ /^#{1,3} /) {
        push @secs, $cur if defined $cur;
        $cur = ($line =~ /^#{2,3} /) ? $line : undef;
        next;
      }
      $cur .= $line if defined $cur;
    }
    push @secs, $cur if defined $cur;
    my $best = undef;
    for my $s (@secs) {
      next unless index($s, "kantoku auto-fix") >= 0;
      my @miss = grep { index($s, $_) < 0 } @need;
      if (!@miss) { print "OK\n"; exit 0; }
      $best = \@miss if !defined $best || @miss < @$best;
    }
    if (defined $best) { print "MISSING ", join(" ", @$best), "\n"; } else { print "NOSECTION\n"; }
  ' "$@"
}

common=(--enable --release --resume auto-fix.json runs_per_day run_time poll agent_limit_patterns)

fail=0

res_en="$(check_section "${en}" "${common[@]}" default commit)"
case "${res_en}" in
  OK) ;;
  NOSECTION) echo "NG: ${en} に kantoku auto-fix を含む節（## か ### の見出しの範囲）が無い"; fail=1 ;;
  *) echo "NG: ${en} の kantoku auto-fix の節に足りない語がある: ${res_en#MISSING }"; fail=1 ;;
esac

res_ja="$(check_section "${ja}" "${common[@]}" "既定" commit)"
case "${res_ja}" in
  OK) ;;
  NOSECTION) echo "NG: ${ja} に kantoku auto-fix を含む節（## か ### の見出しの範囲）が無い"; fail=1 ;;
  *) echo "NG: ${ja} の kantoku auto-fix の節に足りない語がある: ${res_ja#MISSING }"; fail=1 ;;
esac

# 英語の README のコードブロック（``` か ~~~ で囲んだ範囲）の外に、ひらがな・カタカナが無いこと
perl -CSD -ne '
  BEGIN { $f = 0 }
  if (/^\s*(```|~~~)/) { $f = !$f; next }
  print "$.: $_" if !$f && /[\x{3040}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/;
' "${en}" > "${d}/kana.txt"
if [ -s "${d}/kana.txt" ]; then
  first="$(head -n 1 "${d}/kana.txt")"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 英語と日本語の README に kantoku auto-fix の節があり、語がそろっている。英語の README のコードブロックの外にかなは無い"
exit 0
