#!/usr/bin/env bash
# daihon-check: inside-run-mark/s4-c1
# def-hash: sha256:a0f3fe693b650e9c7661ab3a917f13255d9e3091ff6de11ff534bc738f9f3114
# README の節・段落に GEKIDAN_INSIDE_RUN と DAIHON_AGENT があり、英語の README のコードブロックの外にかなが無いことを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

fail=0

for f in README.md README.ja.md Kantoku/README.md Kantoku/README.ja.md Sakka/README.md Sakka/README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
  fi
done
[ "${fail}" -eq 0 ] || exit 1

# 使い方: blocks <mode> <file> <key> ... 区切ったまとまりのうち key を含むものを NUL 区切りで出す
# mode=section: "## " 見出しの範囲 / mode=para: 空行で区切られたまとまり
# has_marks <mode> <file> <key> <mark>...: key を含むまとまりがあり、そのどれかに mark が全部あれば 0
has_marks() {
  mode="$1"; file="$2"; key="$3"; shift 3
  perl -CSD -e '
    my ($mode, $file, $key, @marks) = @ARGV;
    open(my $fh, "<:encoding(UTF-8)", $file) or exit 3;
    my @blocks; my $cur = "";
    while (my $l = <$fh>) {
      if ($mode eq "section") {
        if ($l =~ /^## /) { push @blocks, $cur; $cur = ""; }
        $cur .= $l;
      } else {
        if ($l =~ /^\s*$/) { push @blocks, $cur; $cur = ""; next; }
        $cur .= $l;
      }
    }
    push @blocks, $cur;
    my @hit = grep { index($_, $key) >= 0 } @blocks;
    if (!@hit) { print "nokey\n"; exit 2; }
    for my $b (@hit) {
      my $ok = 1;
      for my $m (@marks) { $ok = 0 if index($b, $m) < 0; }
      exit 0 if $ok;
    }
    exit 1;
  ' "${mode}" "${file}" "${key}" "$@"
}

check() {
  mode="$1"; file="$2"; key="$3"; shift 3
  out="$(has_marks "${mode}" "${file}" "${key}" "$@")"
  rc=$?
  if [ "${rc}" -eq 2 ]; then
    echo "NG: ${file} に ${key} を含むまとまりが無い"
    fail=1
  elif [ "${rc}" -ne 0 ]; then
    echo "NG: ${file} の ${key} を含むまとまりに $* が揃っていない"
    fail=1
  fi
  : "${out}"
}

check section README.md "gekidan status" GEKIDAN_INSIDE_RUN DAIHON_AGENT
check section README.ja.md "gekidan status" GEKIDAN_INSIDE_RUN DAIHON_AGENT
check para Kantoku/README.md "--enqueue" GEKIDAN_INSIDE_RUN DAIHON_AGENT
check para Kantoku/README.ja.md "--enqueue" GEKIDAN_INSIDE_RUN DAIHON_AGENT
check para Sakka/README.md "SAKKA_PROMPT_FILE" GEKIDAN_INSIDE_RUN
check para Sakka/README.ja.md "SAKKA_PROMPT_FILE" GEKIDAN_INSIDE_RUN

# 英語の README のコードブロック（``` か ~~~ で囲んだ範囲）の外に、ひらがな・カタカナが無いこと
for f in README.md Kantoku/README.md Sakka/README.md; do
  bad="$(perl -CSD -ne '
    BEGIN { $in = 0; $fence = ""; }
    if (!$in && /^\s*(`{3,}|~{3,})/) { $in = 1; $fence = substr($1, 0, 1); next; }
    if ($in) {
      if (/^\s*(`{3,}|~{3,})\s*$/ && substr($1, 0, 1) eq $fence) { $in = 0; }
      next;
    }
    if (/[\p{Hiragana}\p{Katakana}]/) { chomp; print "$.: $_\n"; exit; }
  ' "${f}")"
  if [ -n "${bad}" ]; then
    echo "NG: ${f} のコードブロックの外にかながある: $(printf '%s' "${bad}" | cut -c1-120)"
    fail=1
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: README の節・段落に印があり、英語の README のコードブロックの外にかなが無い"
exit 0
