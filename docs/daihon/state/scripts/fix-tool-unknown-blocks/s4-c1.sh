#!/usr/bin/env bash
# daihon-check: fix-tool-unknown-blocks/s4-c1
# def-hash: sha256:18b5b05fe9cace7f3eaca1bb7eb53d4b2b13ccb4c08c4729f49075a5b0580118
# Kantoku の README（日本語・英語）の build-info の段落と、英語 README のコードブロック外のかなを確かめる
set -u

ja="Kantoku/README.ja.md"
en="Kantoku/README.md"
for f in "${ja}" "${en}"; do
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

# build-info を含む段落（空行で区切られたまとまり）を、NUL で区切って書き出す
extract() {
  perl -CSD -Mutf8 -ne '
    if (/^\s*$/) { print $p, "\0" if length $p && $p =~ /build-info/; $p = ""; next }
    $p .= $_;
    END { print $p, "\0" if length $p && $p =~ /build-info/ }
  ' "$1"
}
extract "${ja}" > "${d}/ja.paras"
extract "${en}" > "${d}/en.paras"

fail=0

if [ ! -s "${d}/ja.paras" ]; then
  echo "NG: ${ja} に build-info を含む段落が無い"
  fail=1
fi
if [ ! -s "${d}/en.paras" ]; then
  echo "NG: ${en} に build-info を含む段落が無い"
  fail=1
fi

# 日本語: どれかの段落に「比べられない」と「merge しない」がどちらもある
if ! perl -CSD -Mutf8 -0 -ne 'BEGIN{$ok=0} $ok=1 if index($_,"比べられない")>=0 && index($_,"merge しない")>=0; END{exit($ok?0:1)}' "${d}/ja.paras"; then
  echo "NG: ${ja} の build-info を含む段落に「比べられない」と「merge しない」をどちらも含むものが無い"
  fail=1
fi
# 日本語: 「判定は変えません」はどの段落にも無い
if perl -CSD -Mutf8 -0 -ne 'BEGIN{$hit=0} $hit=1 if index($_,"判定は変えません")>=0; END{exit($hit?0:1)}' "${d}/ja.paras"; then
  echo "NG: ${ja} の build-info を含む段落に「判定は変えません」が残っている"
  fail=1
fi

# 英語: どれかの段落に (cannot be compared|unknown) と (not merge|blocked) がどちらもある
if ! perl -CSD -Mutf8 -0 -ne 'BEGIN{$ok=0} $ok=1 if (index($_,"cannot be compared")>=0 || index($_,"unknown")>=0) && (index($_,"not merge")>=0 || index($_,"blocked")>=0); END{exit($ok?0:1)}' "${d}/en.paras"; then
  echo "NG: ${en} の build-info を含む段落に「cannot be compared/unknown」と「not merge/blocked」をどちらも含むものが無い"
  fail=1
fi
# 英語: 「Neither changes the verdict」はどの段落にも無い
if perl -CSD -Mutf8 -0 -ne 'BEGIN{$hit=0} $hit=1 if index($_,"Neither changes the verdict")>=0; END{exit($hit?0:1)}' "${d}/en.paras"; then
  echo "NG: ${en} の build-info を含む段落に「Neither changes the verdict」が残っている"
  fail=1
fi

# 英語 README のコードブロック（``` か ~~~ の囲み）の外に、ひらがな・カタカナが無い
perl -CSD -Mutf8 -ne '
  if (/^\s*(```|~~~)/) { $in = !$in; next }
  next if $in;
  print "$.: $_" if /[\x{3041}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/;
' "${en}" > "${d}/kana.txt"
if [ -s "${d}/kana.txt" ]; then
  first="$(head -n 1 "${d}/kana.txt" | cut -c1-120)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（例: ${first}）"
  fail=1
fi

exit "${fail}"
