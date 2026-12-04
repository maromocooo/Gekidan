#!/usr/bin/env bash
# daihon-check: readme-english/s2-c1
# def-hash: sha256:f3a1d7fcea6dad560561bab1ab033fe8f9f4f426d060ed8cafdb743c1960724d
# 8 つの README のコードブロックにある daihon・kantoku・sakka のコマンドの行から、
# 道具の名前のすぐあとの「-」で始まらない最初の語を集め、
# それぞれの道具の --help の Commands: の一覧にサブコマンドとして出ていることを確かめる。
set -u

command -v perl >/dev/null 2>&1 || { echo "perl が無いので実行できない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

readmes="README.md README.ja.md Daihon/README.md Daihon/README.ja.md Sakka/README.md Sakka/README.ja.md Kantoku/README.md Kantoku/README.ja.md"

fail=0
for f in ${readmes}; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
  fi
done

# 道具の実行ファイル: このリポジトリでビルドしたものを先に、無ければ PATH から
find_tool() {
  case "$1" in
    daihon) p="Daihon/target/release/daihon" ;;
    kantoku) p="Kantoku/target/release/kantoku" ;;
    sakka) p="Sakka/target/release/sakka" ;;
  esac
  if [ -x "${p}" ]; then
    echo "${p}"
  elif command -v "$1" >/dev/null 2>&1; then
    command -v "$1"
  else
    echo ""
  fi
}

for t in daihon kantoku sakka; do
  bin="$(find_tool "${t}")"
  if [ -z "${bin}" ]; then
    echo "${t} の実行ファイルが見つからないので実行できない"
    exit 77
  fi
  if ! "${bin}" --help > "${d}/${t}.help" 2>&1; then
    echo "NG: ${t} --help が失敗した（${bin}）"
    cat "${d}/${t}.help"
    fail=1
  fi
  # --help の Commands: の節からサブコマンドの名前を取り出す
  perl -ne '
    if (/^Commands:\s*$/) { $in = 1; next }
    if ($in) {
      if (/^\s*$/ || /^\S/) { $in = 0; next }
      print "$1\n" if /^\s+([A-Za-z0-9][A-Za-z0-9_-]*)/;
    }
  ' "${d}/${t}.help" > "${d}/${t}.cmds"
  echo "${t} のサブコマンド: $(tr '\n' ' ' < "${d}/${t}.cmds")"
done

# コードブロックから、道具・語・場所を取り出す
existing=""
for f in ${readmes}; do
  [ -f "${f}" ] && existing="${existing} ${f}"
done
# shellcheck disable=SC2086
perl -ne '
  BEGIN { $in = 0 }
  if (/^\s*(```|~~~)/) { $in = !$in; next }
  if ($in) {
    my $l = $_; chomp $l;
    $l =~ s/^\s+//;
    $l =~ s/^\$\s+//;
    while ($l =~ s/^[A-Za-z_][A-Za-z0-9_]*=(?:"[^"]*"|\x27[^\x27]*\x27|\S*)\s+//) {}
    if ($l =~ /^(daihon|kantoku|sakka)(?:\s+(.*))?$/) {
      my ($t, $rest) = ($1, defined $2 ? $2 : "");
      for my $x (split /\s+/, $rest) {
        next if $x eq "";
        next if $x =~ /^-/;
        print "$t\t$x\t$ARGV:$.\n";
        last;
      }
    }
  }
  } continue {
  if (eof) { close ARGV; $in = 0 }
' ${existing} > "${d}/words.tsv"

total=0
missing=0
while IFS="$(printf '\t')" read -r t w loc; do
  [ -n "${t}" ] || continue
  total=$((total + 1))
  if grep -Fxq -- "${w}" "${d}/${t}.cmds"; then
    :
  else
    echo "NG: ${loc}: 「${t} ${w}」の ${w} が ${t} --help のサブコマンドに無い"
    missing=$((missing + 1))
  fi
done < "${d}/words.tsv"

echo "集めた語: ${total} 個（異なる組: $(cut -f1,2 "${d}/words.tsv" | sort -u | tr '\t' ' ' | tr '\n' ',' | sed 's/,$//')）"
echo "--help のサブコマンドに無いもの: ${missing} 個"

if [ "${missing}" -ne 0 ] || [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 集めた語はどれも、その道具の --help にサブコマンドとして出ている"
exit 0
