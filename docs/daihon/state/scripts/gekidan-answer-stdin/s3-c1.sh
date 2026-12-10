#!/usr/bin/env bash
# daihon-check: gekidan-answer-stdin/s3-c1
# def-hash: sha256:137b931c121e4d66d41e3fc72275f3555db93df5b946bfa3bdf524fa95b26cdb
# README.md と README.ja.md の「gekidan answer」の節に --text - と <<'EOF' があり、
# README.md のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

rc=0
for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    rc=1
    continue
  fi
  # 見出し（## か ###）に「gekidan answer」を含む節を、次の ## / ### 見出しまで取り出して調べる。
  # コードブロック（``` / ~~~）の中の行は見出しとして扱わない。
  res="$(perl -CSD -ne '
    BEGIN { $in=0; $fence=0; $found=0; $ok=0; $t=0; $e=0; }
    if (/^\s*(```|~~~)/) { $fence = !$fence; }
    elsif (!$fence && /^(##|###) /) {
      if ($in) { $found=1; $ok=1 if ($t && $e); }
      $in = (/gekidan answer/) ? 1 : 0;
      $t=0; $e=0;
    }
    if ($in) {
      $t=1 if index($_, "--text -") >= 0;
      $e=1 if index($_, "<<\x27EOF\x27") >= 0;
    }
    END {
      if ($in) { $found=1; $ok=1 if ($t && $e); }
      print $found ? ($ok ? "ok" : "missing") : "nosection";
    }
  ' "${f}")"
  case "${res}" in
    ok) ;;
    nosection)
      echo "NG: ${f} に「gekidan answer」を見出しに含む ## / ### の節が無い"
      rc=1 ;;
    *)
      echo "NG: ${f} の「gekidan answer」の節に --text - と <<'EOF' の両方がそろっていない"
      rc=1 ;;
  esac
done

if [ -f README.md ]; then
  kana="$(perl -CSD -ne '
    BEGIN { $fence=0; }
    if (/^\s*(```|~~~)/) { $fence = !$fence; next; }
    next if $fence;
    if (/[\p{Hiragana}\p{Katakana}]/) { chomp; print "$.: $_\n"; }
  ' README.md)"
  if [ -n "${kana}" ]; then
    first="$(printf '%s\n' "${kana}" | head -n 1 | cut -c1-120)"
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある（${first}）"
    rc=1
  fi
fi

exit "${rc}"
