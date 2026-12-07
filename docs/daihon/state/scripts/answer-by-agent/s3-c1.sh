#!/usr/bin/env bash
# daihon-check: answer-by-agent/s3-c1
# def-hash: sha256:6eeb3a8bbba3da5e9b4dab22338cf63ffb6e27f8808f344b17d6f3fa53afd923
# README の節に、代理の答え・DAIHON_AGENT・proxy_answers・owner の説明があるかを確かめる
set -u

for f in README.md README.ja.md Sakka/README.md Sakka/README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 節に分ける（コードブロックの中の見出しは見出しとして扱わない）
# $1: ファイル, $2: 見出しの正規表現, $3: 出力先の接頭辞
split_sections() {
  perl -CSD -e '
    my ($file, $re, $prefix) = @ARGV;
    open(my $in, "<", $file) or die;
    my $code = 0; my $n = 0; my $out;
    while (my $line = <$in>) {
      if ($line =~ /^\s*(```|~~~)/) { $code = !$code; }
      if (!$code && $line =~ /$re/) {
        $n++;
        close($out) if $out;
        open($out, ">", sprintf("%s.%03d", $prefix, $n)) or die;
      }
      print $out $line if $out;
    }
    close($out) if $out;
  ' "$1" "$2" "$3"
}

# $1: ファイル, $2: 見出しの正規表現, $3: 節を選ぶ語, $4..: 選んだ節に要る語
# 選ぶ語を含む節のうち、要る語を全部含む節が 1 つでもあれば通る
check_file() {
  local file="$1" re="$2" key="$3"
  shift 3
  local prefix="${d}/$(echo "${file}" | tr '/.' '__')"
  split_sections "${file}" "${re}" "${prefix}"
  local found=0 ok=0 s w all
  for s in "${prefix}".*; do
    [ -f "${s}" ] || continue
    grep -qF -- "${key}" "${s}" || continue
    found=1
    all=1
    for w in "$@"; do
      grep -qF -- "${w}" "${s}" || { all=0; break; }
    done
    if [ "${all}" = 1 ]; then ok=1; break; fi
  done
  if [ "${found}" = 0 ]; then
    echo "NG: ${file} に ${key} を含む節が無い"
    return 1
  fi
  if [ "${ok}" = 0 ]; then
    for w in "$@"; do
      local any=0
      for s in "${prefix}".*; do
        [ -f "${s}" ] || continue
        grep -qF -- "${key}" "${s}" || continue
        grep -qF -- "${w}" "${s}" && any=1
      done
      if [ "${any}" = 0 ]; then
        echo "NG: ${file} の ${key} を含む節に ${w} が無い"
        return 1
      fi
    done
    echo "NG: ${file} の ${key} を含む節に、要る語（$*）が全部そろった節が無い"
    return 1
  fi
  return 0
}

rc=0
check_file README.md '^## ' 'gekidan status' 'gekidan answer' 'DAIHON_AGENT' 'proxy_answers' || rc=1
check_file README.ja.md '^## ' 'gekidan status' 'gekidan answer' 'DAIHON_AGENT' 'proxy_answers' '代理が答えた' || rc=1
check_file Sakka/README.md '^###? ' 'sakka answer' 'DAIHON_AGENT' 'owner' || rc=1
check_file Sakka/README.ja.md '^###? ' 'sakka answer' 'DAIHON_AGENT' 'owner' || rc=1

# 英語の README のコードブロックの外に、ひらがなとカタカナが無い
for f in README.md Sakka/README.md; do
  bad="$(perl -CSD -ne 'if (/^\s*(```|~~~)/) { $c = !$c; next } print "$.: $_" if !$c && /[\x{3040}-\x{30FF}]/' "${f}" | head -n 1)"
  if [ -n "${bad}" ]; then
    echo "NG: ${f} のコードブロックの外にひらがなかカタカナがある（${bad}）"
    rc=1
  fi
done

exit "${rc}"
