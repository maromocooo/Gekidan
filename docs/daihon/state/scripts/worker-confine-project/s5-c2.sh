#!/usr/bin/env bash
# daihon-check: worker-confine-project/s5-c2
# def-hash: sha256:3b3e71c414908b942b33462efcf2179dd665adac53245bb1830dfc596dd1231c
# Kantoku の README（英語・日本語）の [confine] の節に、試しの呼び出し（probe）のことが書いてあるかと、
# 英語の README のコードブロックの外にひらがな・カタカナが無いかを確かめる。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# `## ` か `### ` の見出しで区切った節のうち、`[confine]` を含む節を全部抜き出す（コードブロックの中の行は見出しに数えない）
extract() {
  perl -e '
    my $f = shift; open(my $h, "<:encoding(UTF-8)", $f) or die;
    binmode(STDOUT, ":encoding(UTF-8)");
    my @secs = (""); my $fence = 0;
    while (my $l = <$h>) {
      if ($l =~ /^\s*(```|~~~)/) { $fence = !$fence; }
      elsif (!$fence && $l =~ /^#{2,3} /) { push @secs, ""; }
      $secs[-1] .= $l;
    }
    for my $s (@secs) { print $s if index($s, "[confine]") >= 0; }
  ' "$1"
}
extract "${en}" > "${d}/en.txt"
extract "${ja}" > "${d}/ja.txt"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ -s "${d}/en.txt" ] || ng "${en} に [confine] を含む節が無い"
[ -s "${d}/ja.txt" ] || ng "${ja} に [confine] を含む節が無い"

# 節の中に正規表現（大文字小文字を問わない）が当たるか
has() {
  perl -CA -e '
    my ($f, $re) = @ARGV; open(my $h, "<:encoding(UTF-8)", $f) or die;
    local $/; my $t = <$h>; $t =~ s/\s+/ /g;
    exit($t =~ /$re/i ? 0 : 1);
  ' "$1" "$2"
}

# 英語の節
E="${d}/en.txt"
if [ -s "${E}" ]; then
  has "${E}" '`files\+shell`' || ng "英語の節に files+shell が無い"
  has "${E}" '(probe|trial|test (call|run|launch))' || ng "英語の節に試しの呼び出し（probe など）の記述が無い"
  has "${E}" '(decoy|bait|canary)' || ng "英語の節におとりのファイル（decoy など）の記述が無い"
  has "${E}" '(probe|trial|decoy|bait|canary).{0,400}(settings file|settings).{0,200}version|version.{0,200}settings.{0,400}(probe|trial|decoy|bait|canary)|(probe|trial|decoy|bait|canary).{0,400}version.{0,200}settings|settings.{0,200}version.{0,400}(probe|trial|decoy|bait|canary)' || ng "英語の節に、設定のファイルの中身か Claude Code の版が変わったときだけ試すことが書いてない"
  has "${E}" '(claude code|claude).{0,40}version|version.{0,40}(claude code|claude)|claude --version' || ng "英語の節に Claude Code の版の記述が無い"
  has "${E}" '(before|ahead of).{0,80}(real|actual|main) (run|launch|start|call)|(real|actual|main) (run|launch|start|call).{0,200}(after|only (once|if|when))|before (starting|launching|the) .{0,40}(model|developer|run)' || ng "英語の節に、本番の前に試すことが書いてない"
  has "${E}" '(refus|deni|not permitted|blocked|rejected)' || ng "英語の節に、おとりを読んで断られるのを見ることが書いてない"
  has "${E}" '(cache|record|remember|log|list|note)[a-z]*.{0,200}state (directory|dir|folder)|state (directory|dir|folder).{0,200}(cache|record|remember|kept|stored)' || ng "英語の節に控えの置き場（状態の置き場）の記述が無い"
  has "${E}" '(decoy|bait|canary).{0,300}(read|leak|appear|shows? up|seen).{0,300}(starts? nothing|not start|does not start|doesn.t start|never start|refus|no (real|main) run|without starting)' || ng "英語の節に、おとりが読めたら起こさないことが書いてない"
  has "${E}" '(3|three) (times|attempts|tries|calls|probes)|up to (3|three)|(3|three) at most' || ng "英語の節に、3 回まで試すことが書いてない"
  has "${E}" '(3|three) (times|attempts|tries|calls|probes).{0,300}(starts? nothing|not start|does not start|doesn.t start|never start|no (real|main) run|without starting)|up to (3|three).{0,300}(starts? nothing|not start|does not start|doesn.t start|never start|no (real|main) run|without starting)' || ng "英語の節に、3 回とも断られた印が無ければ起こさないことが書いてない"
  has "${E}" '(`files`[^+].{0,120}(no|not|never|skip|without)[a-z ]{0,30}(probe|trial|test|decoy))|((no|not|never|skip|without)[a-z ]{0,30}(probe|trial|test|decoy).{0,120}`files`[^+])|(only (with|for|in|under) `files\+shell`)|(`files\+shell` only)' || ng "英語の節に、files では試さないことが書いてない"
fi

# 日本語の節
J="${d}/ja.txt"
if [ -s "${J}" ]; then
  has "${J}" '`files\+shell`' || ng "日本語の節に files+shell が無い"
  has "${J}" '試し' || ng "日本語の節に試しの呼び出しの記述が無い"
  has "${J}" 'おとり' || ng "日本語の節におとりのファイルの記述が無い"
  has "${J}" '設定のファイル.{0,80}(版|バージョン)|(版|バージョン).{0,80}設定のファイル' || ng "日本語の節に、設定のファイルの中身か Claude Code の版が変わったときだけ試すことが書いてない"
  has "${J}" 'Claude Code.{0,20}(版|バージョン)|claude --version' || ng "日本語の節に Claude Code の版の記述が無い"
  has "${J}" '本番' || ng "日本語の節に、本番の前に試すことが書いてない"
  has "${J}" '断ら|拒ま|Operation not permitted' || ng "日本語の節に、おとりを読んで断られるのを見ることが書いてない"
  has "${J}" '控え' || ng "日本語の節に控え（とその置き場）の記述が無い"
  has "${J}" '控え.{0,200}(状態の置き場|置き場|置き)|(状態の置き場|置き場).{0,200}控え' || ng "日本語の節に控えの置き場の記述が無い"
  has "${J}" 'おとり.{0,200}(読め|出).{0,200}起こさ' || ng "日本語の節に、おとりが読めたら起こさないことが書いてない"
  has "${J}" '(3|３|三) ?回' || ng "日本語の節に、3 回まで試すことが書いてない"
  has "${J}" '(3|３|三) ?回.{0,300}起こさ' || ng "日本語の節に、3 回とも断られた印が無ければ起こさないことが書いてない"
  has "${J}" '`files`[^+].{0,80}試さ|試さ.{0,80}`files`[^+]|`files`[^+].{0,80}試しま?せん' || ng "日本語の節に、files では試さないことが書いてない"
fi

# 英語の README のコードブロックの外の行に grep -nP '[\x{3040}-\x{30FF}]' を当てる（同じ正規表現を perl で当てる）
perl -e '
  my $f = shift; open(my $h, "<:encoding(UTF-8)", $f) or die;
  binmode(STDOUT, ":encoding(UTF-8)");
  my $fence = 0; my $n = 0;
  while (my $l = <$h>) {
    $n++;
    if ($l =~ /^\s*(```|~~~)/) { $fence = !$fence; next; }
    next if $fence;
    print "$n:$l" if $l =~ /[\x{3040}-\x{30FF}]/;
  }
' "${en}" > "${d}/kana.txt"
if [ -s "${d}/kana.txt" ]; then
  cat "${d}/kana.txt"
  ng "${en} のコードブロックの外にひらがなかカタカナの行がある（$(wc -l < "${d}/kana.txt" | tr -d ' ') 行）"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 両方の README の [confine] の節に試しの呼び出しのことが書いてあり、英語の README のコードブロックの外にかなが無い"
exit 0
