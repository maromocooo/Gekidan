#!/usr/bin/env bash
# daihon-check: readme-tag-notes/s3-c1
# def-hash: sha256:cad5a6669ce7037926a0392878a21c41dfbfe2d15c66f334b880cf2a135a3ad6
# be63a50 の README.md・README.ja.md と今の README の、scripts/build-tools.sh を含む
# 最初のコードブロックの中身を比べ、今の README.md のコードブロックの外にひらがな・カタカナが無いことを見る。
set -u

base="be63a50"

if ! command -v git >/dev/null 2>&1 || ! command -v perl >/dev/null 2>&1; then
  echo "git か perl が無いので確かめられない"
  exit 77
fi
if ! git cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "commit ${base} がこの clone に無いので確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 行頭のバッククォート 3 つで囲まれたブロックのうち、scripts/build-tools.sh を含む最初のものの中身を出す。
# 見つからなければ終了コード 3。
extract() {
  perl -ne '
    if (/^```/) {
      if ($in) { if ($buf =~ m{scripts/build-tools\.sh}) { print $buf; $found = 1; exit 0 } $in = 0; $buf = "" }
      else { $in = 1; $buf = "" }
      next;
    }
    $buf .= $_ if $in;
    END { exit 3 unless $found }
  ' "$1"
}

ng=0
for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: 今の ${f} が無い"
    ng=1
    continue
  fi
  if ! git show "${base}:${f}" > "${d}/old" 2>/dev/null; then
    echo "NG: git show ${base}:${f} が読めない"
    ng=1
    continue
  fi
  if ! extract "${d}/old" > "${d}/old-block"; then
    echo "NG: ${base} の ${f} に scripts/build-tools.sh を含むコードブロックが無い"
    ng=1
    continue
  fi
  if ! extract "${f}" > "${d}/new-block"; then
    echo "NG: 今の ${f} に scripts/build-tools.sh を含むコードブロックが無い"
    ng=1
    continue
  fi
  if ! cmp -s "${d}/old-block" "${d}/new-block"; then
    echo "NG: ${f} の scripts/build-tools.sh を含む最初のコードブロックの中身が ${base} と違う"
    diff "${d}/old-block" "${d}/new-block" | head -20
    ng=1
  fi
done

if [ -f README.md ]; then
  kana="$(perl -CSD -ne '
    if (/^```/) { $in = !$in; next }
    next if $in;
    if (/([\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}])/) { print "$.: $_" }
  ' README.md)"
  if [ -n "${kana}" ]; then
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある"
    printf '%s\n' "${kana}" | head -10
    ng=1
  fi
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: 2 つの README とも build-tools.sh のコードブロックは ${base} と同じ。README.md のコードブロックの外にひらがな・カタカナは無い"
exit 0
