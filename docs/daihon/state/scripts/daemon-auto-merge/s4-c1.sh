#!/usr/bin/env bash
# daihon-check: daemon-auto-merge/s4-c1
# def-hash: sha256:02d1bb8b9405cc90176a33d17f2002f86a10b9b0a6bcc1193d5d4eab868552d7
# Kantoku の README（英語・日本語）の `kantoku auto-fix` の節に、dev への自動 merge と
# 判断待ちの 3 つの選択肢などが書いてあり、英語の README のコードブロックの外にかなが無いことを確かめる。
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

# `## ` か `### ` の見出し（コードブロックの外）で区切った節のうち、
# `kantoku auto-fix` を含むものを 1 つずつ別のファイルに書き出す。
split_sections() {
  # $1: README, $2: 書き出し先の接頭辞
  perl -CSD -e '
    my ($file, $prefix) = @ARGV;
    open(my $fh, "<:encoding(UTF-8)", $file) or die;
    my @secs; my $cur = ""; my $fence = 0;
    while (my $l = <$fh>) {
      if ($l =~ /^\s*(```|~~~)/) { $fence = !$fence; $cur .= $l; next; }
      if (!$fence && $l =~ /^#{2,3} /) { push @secs, $cur; $cur = $l; next; }
      $cur .= $l;
    }
    push @secs, $cur;
    my $n = 0;
    for my $s (@secs) {
      next unless index($s, "kantoku auto-fix") >= 0;
      next unless $s =~ /^#{2,3} /;
      $n++;
      open(my $o, ">:encoding(UTF-8)", "$prefix.$n") or die;
      print $o $s; close $o;
    }
  ' "$1" "$2"
}

split_sections "${en}" "${d}/en" || { echo "NG: ${en} を読めない"; exit 1; }
split_sections "${ja}" "${d}/ja" || { echo "NG: ${ja} を読めない"; exit 1; }

# 節の中に文字列があるか（固定文字列）
has() { grep -qF -- "$2" "$1"; }
# 大文字小文字を区別しない
hasi() { grep -qiF -- "$2" "$1"; }

labels=("dev に入れる" "修正ループの順番待ちに戻す" "このシナリオを止める")

check_ja() {
  local s="$1" w
  for w in "kantoku auto-fix" "auto-fix/" "dev" "main" "push" "サブモジュール" "${labels[@]}"; do
    if ! has "${s}" "${w}"; then
      echo "「${w}」が無い"
      return 1
    fi
  done
  return 0
}

check_en() {
  local s="$1" w
  for w in "kantoku auto-fix" "auto-fix/" "dev" "main" "push" "submodule" "${labels[@]}"; do
    if ! has "${s}" "${w}"; then
      echo "「${w}」が無い"
      return 1
    fi
  done
  # 3 つの選択肢に当たる英語の文
  if ! hasi "${s}" "merge into dev"; then
    echo "「dev に入れる」に当たる英語（merge into dev）が無い"
    return 1
  fi
  if ! hasi "${s}" "put back in the fix queue"; then
    echo "「修正ループの順番待ちに戻す」に当たる英語（put back in the fix queue）が無い"
    return 1
  fi
  if ! hasi "${s}" "stop this scenario"; then
    echo "「このシナリオを止める」に当たる英語（stop this scenario）が無い"
    return 1
  fi
  return 0
}

ok_ja=0; why_ja="kantoku auto-fix を含む節が無い"
for s in "${d}"/ja.*; do
  [ -f "${s}" ] || continue
  if r="$(check_ja "${s}")"; then ok_ja=1; break; else why_ja="${r}"; fi
done
if [ "${ok_ja}" -ne 1 ]; then
  echo "NG: ${ja} の kantoku auto-fix の節に ${why_ja}"
  exit 1
fi

ok_en=0; why_en="kantoku auto-fix を含む節が無い"
for s in "${d}"/en.*; do
  [ -f "${s}" ] || continue
  if r="$(check_en "${s}")"; then ok_en=1; break; else why_en="${r}"; fi
done
if [ "${ok_en}" -ne 1 ]; then
  echo "NG: ${en} の kantoku auto-fix の節に ${why_en}"
  exit 1
fi

# 英語の README のコードブロックの外に、ひらがなとカタカナが無い
kana="$(perl -CSD -ne 'BEGIN{$f=0} if(/^\s*(```|~~~)/){$f=!$f;next} next if $f; if(/[\x{3040}-\x{309F}\x{30A0}-\x{30FF}]/){print "$.\n"; exit}' "${en}")"
if [ -n "${kana}" ]; then
  echo "NG: ${en} の ${kana} 行目に、コードブロックの外のひらがなかカタカナがある"
  exit 1
fi

echo "OK: 英語と日本語の README の kantoku auto-fix の節に、必要な語と 3 つの選択肢がある"
exit 0
