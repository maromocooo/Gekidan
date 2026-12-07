#!/usr/bin/env bash
# daihon-check: status-enqueue-ready/s2-c1
# def-hash: sha256:6a9665ffaa7e4946917fb74c8572135e3aed90a942dbebecf9a17ce9e00c9ef6
# README.md と README.ja.md の「gekidan status を含む節（## 見出しの範囲）」に
# enqueue_ready と kantoku fix --enqueue があり、README.md のコードブロックの外に
# ひらがな・カタカナが無いことを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

fail=0

for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  # ``` の囲みの中の "## " は見出しとして数えない。
  # gekidan status を含む節のうち、enqueue_ready と kantoku fix --enqueue の両方を含む節があれば OK。
  res="$(perl -CSD -e '
    my ($in_code, $sec, @secs) = (0, "");
    while (my $l = <>) {
      if ($l =~ /^\s*(```|~~~)/) { $in_code = !$in_code; }
      if (!$in_code && $l =~ /^## /) { push @secs, $sec; $sec = ""; }
      $sec .= $l;
    }
    push @secs, $sec;
    my ($has_status, $ok) = (0, 0);
    for my $s (@secs) {
      next unless index($s, "gekidan status") >= 0;
      next unless $s =~ /^## /;
      $has_status = 1;
      if (index($s, "enqueue_ready") >= 0 && index($s, "kantoku fix --enqueue") >= 0) { $ok = 1; }
    }
    print $ok ? "ok" : ($has_status ? "missing" : "nosection");
  ' "${f}")"
  case "${res}" in
    ok) ;;
    nosection)
      echo "NG: ${f} に gekidan status を含む ## 見出しの節が無い"
      fail=1 ;;
    *)
      echo "NG: ${f} の gekidan status を含む節に enqueue_ready と kantoku fix --enqueue の両方がある節が無い"
      fail=1 ;;
  esac
done

if [ -f README.md ]; then
  kana="$(perl -CSD -ne '
    if (/^\s*(```|~~~)/) { $c = !$c; next; }
    next if $c;
    if (/[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) { print "$.: $_"; }
  ' README.md)"
  if [ -n "${kana}" ]; then
    first="$(printf '%s\n' "${kana}" | head -n 1)"
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある（${first}）"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: README.md と README.ja.md の gekidan status の節に enqueue_ready と kantoku fix --enqueue があり、README.md のコードブロックの外にかなが無い"
exit 0
