#!/usr/bin/env bash
# daihon-check: daemon-merge-all-auto/s2-c1
# def-hash: sha256:1f40921d64f71dd30f80a8800286b7953f128258d4011daf28543a3949e78b92
# Kantoku の README（英語・日本語）の `kantoku auto-fix` を含む節に、
# dev に入れる条件として担当のシナリオの自動のチェックが全部通っていることが書いてあるかを確かめる。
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

# `kantoku auto-fix` を含む節（`## ` か `### ` の見出しから次の見出しまで）を取り出す。
# フェンスで囲んだコードブロックの中の行は見出しとみなさない。
extract() {
  perl -CSD -e '
    my @secs; my $cur = ""; my $fence = 0;
    while (my $l = <STDIN>) {
      if ($l =~ /^\s*(```|~~~)/) { $fence = !$fence; }
      if (!$fence && $l =~ /^#{2,3} /) { push @secs, $cur if length $cur; $cur = ""; }
      $cur .= $l;
    }
    push @secs, $cur if length $cur;
    for my $s (@secs) { print $s if index($s, "kantoku auto-fix") >= 0 && $s =~ /^#{2,3} /; }
  ' < "$1"
}

extract "${en}" > "${d}/en.md"
extract "${ja}" > "${d}/ja.md"

rc=0

if [ ! -s "${ja}" ] || [ ! -s "${d}/ja.md" ]; then
  echo "NG: ${ja} に kantoku auto-fix を含む節が無い"
  rc=1
elif ! perl -ne '$ok=1 if /dev/ && /担当のシナリオ/ && /自動のチェック/ && /全部通/; END { exit($ok ? 0 : 1) }' "${d}/ja.md"; then
  echo "NG: 日本語の節に、dev に入れる条件として担当のシナリオの自動のチェックが全部通っていることが書いてない"
  rc=1
fi

if [ ! -s "${d}/en.md" ]; then
  echo "NG: ${en} に kantoku auto-fix を含む節が無い"
  rc=1
elif ! perl -ne '$ok=1 if /(automated checks|auto checks)/ && /pass/; END { exit($ok ? 0 : 1) }' "${d}/en.md"; then
  echo "NG: 英語の節に automated checks（か auto checks）と pass を含む文が無い"
  rc=1
fi

kana="$(perl -CSD -ne 'if (/^\s*(```|~~~)/) { $f = !$f; next } print "$.: $_" if !$f && /[\x{3041}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/' "${en}")"
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1 | cut -c 1-120)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  rc=1
fi

if [ "${rc}" -eq 0 ]; then
  echo "OK: 日本語・英語の節とも条件が書いてあり、英語の README のコードブロックの外にかなが無い"
fi
exit "${rc}"
