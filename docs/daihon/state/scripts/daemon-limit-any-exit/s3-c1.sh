#!/usr/bin/env bash
# daihon-check: daemon-limit-any-exit/s3-c1
# def-hash: sha256:0394733aff58a774298cc06c6cadd2b379d3ff82016184475fa78af14c6ab521
# Kantoku の README（英語・日本語）の kantoku auto-fix の節（daemon-auto-fix の s5-c1 と同じ切り方）に、
# 上限の文と設定のキーと [] がインラインコードとして出ていて、既定・まだ確かめていないことが書いてあり、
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
# 求める語がそろう節があるかを調べる。コードブロックの中の `# ` 行は見出しとみなさない。
# 引数: ファイル インラインコードで求める語の数 語...（先頭から指定の数はインラインコードとして、残りは文字列として）
# 出力: "OK"、"MISSING <足りない語>"（いちばん近い節のもの）、"NOSECTION"
check_section() {
  perl -CSDA -e '
    my ($file, $ncode, @need) = @ARGV;
    my @code_need = @need[0 .. $ncode - 1];
    my @text_need = @need[$ncode .. $#need];
    open(my $fh, "<:encoding(UTF-8)", $file) or die "open: $!";
    my @secs; my $cur = undef; my $codes = undef; my $fence = 0;
    while (my $line = <$fh>) {
      if ($line =~ /^\s*(```|~~~)/) { $fence = !$fence; $cur .= $line if defined $cur; next; }
      if (!$fence && $line =~ /^#{1,3} /) {
        push @secs, [$cur, $codes] if defined $cur;
        if ($line =~ /^#{2,3} /) { $cur = $line; $codes = {}; } else { $cur = undef; $codes = undef; }
        next;
      }
      next unless defined $cur;
      $cur .= $line;
      if (!$fence) {
        while ($line =~ /`([^`]+)`/g) { $codes->{$1} = 1; }
      }
    }
    push @secs, [$cur, $codes] if defined $cur;
    my $best = undef;
    for my $p (@secs) {
      my ($s, $c) = @$p;
      next unless index($s, "kantoku auto-fix") >= 0;
      my @miss = ((map { "`$_`" } grep { !exists $c->{$_} } @code_need),
                  (grep { index($s, $_) < 0 } @text_need));
      if (!@miss) { print "OK\n"; exit 0; }
      $best = \@miss if !defined $best || @miss < @$best;
    }
    if (defined $best) { print "MISSING ", join(" ", @$best), "\n"; } else { print "NOSECTION\n"; }
  ' "$@"
}

codes=("hit your limit" "hit your session limit" "hit your weekly limit" "hit your usage limit" "usage limit reached" "usage_limit_reached" "agent_limit_patterns" "[]")
n="${#codes[@]}"

fail=0

res_en="$(check_section "${en}" "${n}" "${codes[@]}" "default" "not yet verified")"
case "${res_en}" in
  OK) ;;
  NOSECTION) echo "NG: ${en} に kantoku auto-fix を含む節（## か ### の見出しの範囲）が無い"; fail=1 ;;
  *) echo "NG: ${en} の kantoku auto-fix の節に足りないものがある: ${res_en#MISSING }"; fail=1 ;;
esac

res_ja="$(check_section "${ja}" "${n}" "${codes[@]}" "既定" "まだ確かめていない")"
case "${res_ja}" in
  OK) ;;
  NOSECTION) echo "NG: ${ja} に kantoku auto-fix を含む節（## か ### の見出しの範囲）が無い"; fail=1 ;;
  *) echo "NG: ${ja} の kantoku auto-fix の節に足りないものがある: ${res_ja#MISSING }"; fail=1 ;;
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
echo "OK: 英語と日本語の README の kantoku auto-fix の節に上限の文・agent_limit_patterns・[] がインラインコードで出ていて、既定とまだ確かめていないことが書いてある。英語の README のコードブロックの外にかなは無い"
exit 0
