#!/usr/bin/env bash
# daihon-check: auto-fix-branches-merge/s4-c1
# def-hash: sha256:d9e960907945e9a05f8b14058b8be4db1b526d19abd3046dd97273bd04c5f1dc
# Kantoku の README（英語・日本語）の `kantoku auto-fix` の節に、枝の merge の決まりが書いてあるか、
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

# コードブロックの外の行だけを残す（コードブロックの中の行は空行にして、行番号を保つ）
perl -CSD -ne '
  if (/^\s*(```|~~~)/) { $in = !$in; print "\n"; next }
  print($in ? "\n" : $_);
' "${en}" > "${d}/en_outside.md"

# `kantoku auto-fix` を含む節（`## ` か `### ` の見出しから、同じか上の段の次の見出しの前まで）を 1 つずつ書き出す
extract_sections() {
  # $1: ファイル, $2: 書き出す先の頭
  perl -CSDA -e '
    my ($file, $prefix) = @ARGV;
    open(my $fh, "<:encoding(UTF-8)", $file) or die "open: $!";
    my @lines = <$fh>; close $fh;
    my $in = 0; my @heads;
    for my $i (0..$#lines) {
      my $l = $lines[$i];
      if ($l =~ /^\s*(```|~~~)/) { $in = !$in; next }
      next if $in;
      if ($l =~ /^(##|###) /) { push @heads, [$i, length($1)] }
    }
    my $n = 0;
    for my $h (0..$#heads) {
      my ($start, $lv) = @{$heads[$h]};
      my $end = scalar(@lines);
      for my $k ($h+1..$#heads) {
        if ($heads[$k][1] <= $lv) { $end = $heads[$k][0]; last }
      }
      my $text = join("", @lines[$start..$end-1]);
      next unless index($text, "kantoku auto-fix") >= 0;
      $n++;
      open(my $o, ">:encoding(UTF-8)", "${prefix}${n}.md") or die "write: $!";
      print $o $text; close $o;
    }
  ' "$1" "$2"
}

extract_sections "${en}" "${d}/en_sec_"
extract_sections "${ja}" "${d}/ja_sec_"

has() {
  # $1: ファイル, $2: perl の正規表現（大文字小文字を区別しない、行をまたいでよい）
  perl -CSDA -0777 -e '
    my ($file, $re) = @ARGV;
    open(my $fh, "<:encoding(UTF-8)", $file) or exit 2;
    local $/; my $t = <$fh>; close $fh;
    $t =~ s/\s+/ /g;
    exit($t =~ /$re/i ? 0 : 1);
  ' "$1" "$2"
}

keywords="merge_conflict merge_recheck_failed decision_conflict merges_cleanly after_decision state/"

# 日本語の節の中身
ja_state_text='文字で\s*merge'
ja_state_recheck='見張り直'
ja_state_reattach='付け直'
ja_conflict='ぶつか'
ja_nostop='止めず|止めない|止めません'
ja_queue='順番待ちに戻'
ja_decision='判断待ち'
ja_nostart='回し始めない|回し始めず|回し始めません'

# 英語の節の中身
en_state_text='(not|never|without)[^.]{0,80}(merg\w*)[^.]{0,40}(as text|textual|line by line)|textual(ly)? merg|(as text|textual)[^.]{0,40}(not|never)'
en_state_recheck='re-?(check|watch|verif|run)\w*|watch\w* (it |the script )?again|check\w* (it |them )?again'
en_state_reattach='re-?(record|attach|writ|appl|stamp|generat)\w*|record\w* (it |them )?again|writ\w* (it |them )?again'
en_conflict='conflict'
en_nostop='(not|never|without) (\w+ ){0,3}stop|keeps? (running|going)|instead of stopping'
en_queue='(back|return\w*)[^.]{0,60}queue|queue[^.]{0,40}again|re-?queue'
en_decision='decision'
en_nostart='(not|never|without) (\w+ ){0,3}start|(is|are) not (run|started)|waits?[^.]{0,40}until[^.]{0,60}decision'

check_section() {
  # $1: 節のファイル, $2: ja か en。全部そろえば 0、足りないものを ${d}/miss に書く
  local f="$1" lang="$2" miss="" k
  for k in ${keywords}; do
    if ! grep -qF -- "${k}" "${f}"; then
      miss="${miss} ${k}"
    fi
  done
  if [ "${lang}" = ja ]; then
    has "${f}" "${ja_state_text}" || miss="${miss} 状態の記録を文字でmergeしない"
    has "${f}" "${ja_state_recheck}" || miss="${miss} 見張り直す"
    has "${f}" "${ja_state_reattach}" || miss="${miss} 付け直す"
    has "${f}" "${ja_conflict}" || miss="${miss} ぶつかる"
    has "${f}" "${ja_nostop}" || miss="${miss} 行を止めない"
    has "${f}" "${ja_queue}" || miss="${miss} 順番待ちに戻す"
    has "${f}" "${ja_decision}" || miss="${miss} 判断待ち"
    has "${f}" "${ja_nostart}" || miss="${miss} 回し始めない"
  else
    has "${f}" "${en_state_text}" || miss="${miss} not-merged-as-text"
    has "${f}" "${en_state_recheck}" || miss="${miss} re-check"
    has "${f}" "${en_state_reattach}" || miss="${miss} re-record"
    has "${f}" "${en_conflict}" || miss="${miss} conflict"
    has "${f}" "${en_nostop}" || miss="${miss} not-stop"
    has "${f}" "${en_queue}" || miss="${miss} back-to-queue"
    has "${f}" "${en_decision}" || miss="${miss} decision"
    has "${f}" "${en_nostart}" || miss="${miss} not-start"
  fi
  echo "${miss}" > "${d}/miss"
  [ -z "${miss}" ]
}

ng=0
for lang in en ja; do
  if [ "${lang}" = en ]; then file="${en}"; else file="${ja}"; fi
  found=0
  best=""
  for s in "${d}/${lang}_sec_"*.md; do
    [ -f "${s}" ] || continue
    found=1
    if check_section "${s}" "${lang}"; then
      best="ok"
      break
    fi
    m="$(cat "${d}/miss")"
    if [ -z "${best}" ] || [ "${#m}" -lt "${#best}" ]; then
      best="${m}"
    fi
  done
  if [ "${found}" -eq 0 ]; then
    echo "NG: ${file} に kantoku auto-fix を含む ## か ### の節が無い"
    ng=1
  elif [ "${best}" != "ok" ]; then
    echo "NG: ${file} の kantoku auto-fix の節に足りないもの:${best}"
    ng=1
  fi
done

# 英語の README のコードブロックの外にひらがな・カタカナが無いこと
if printf 'あ\n' | grep -qP '[\x{3040}-\x{30FF}]' 2>/dev/null; then
  grep -nP '[\x{3040}-\x{30FF}]' "${d}/en_outside.md" > "${d}/kana.txt"
else
  perl -CSD -ne 'print "$.:$_" if /[\x{3040}-\x{30FF}]/' "${d}/en_outside.md" > "${d}/kana.txt"
fi
if [ -s "${d}/kana.txt" ]; then
  first="$(head -n 1 "${d}/kana.txt" | cut -c 1-120)"
  cnt="$(grep -c '' "${d}/kana.txt")"
  echo "NG: ${en} のコードブロックの外にひらがな・カタカナの行が ${cnt} 行ある（最初: ${first}）"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
exit 0
