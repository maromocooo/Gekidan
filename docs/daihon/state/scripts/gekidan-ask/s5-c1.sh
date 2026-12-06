#!/usr/bin/env bash
# daihon-check: gekidan-ask/s5-c1
# def-hash: sha256:418cbc193a9be7b486bc95087196cb3a35637ac18566f18b7165b86727f36171
# README.md と README.ja.md の `gekidan status` を含む節に gekidan ask の説明の語があること、
# build-tools.sh を含む最初のコードブロックが 0d73000 と同じこと、
# README.md のコードブロックの外にひらがな・カタカナが無いことを確かめる。

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が見つからない"
  exit 77
fi
if ! git cat-file -e "0d73000^{commit}" 2>/dev/null; then
  echo "commit 0d73000 が手元に無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

# 1) `gekidan status` を含む `## ` 節に、決まった語が全部あるか
for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: 今の ${f} が無い"
    fail=1
    continue
  fi
  # コードの囲みの外の "## " 行で節を区切り、節ごとにファイルへ書き出す
  rm -f "${d}"/sec-*
  awk -v out="${d}/sec-" '
    BEGIN { n = 0 }
    /^[ \t]*```/ { inb = !inb }
    !inb && /^## / { n++ }
    { print > (out n) }
  ' "${f}"
  ok_any=0
  missing_report=""
  for s in "${d}"/sec-*; do
    [ -f "${s}" ] || continue
    grep -qF 'gekidan status' "${s}" || continue
    head1="$(head -n 1 "${s}")"
    miss=""
    for w in 'gekidan ask' '--file' 'config.json' 'enqueue' 'review' 'DAIHON_AGENT'; do
      if ! grep -qF -- "${w}" "${s}"; then
        miss="${miss} ${w}"
      fi
    done
    if [ -z "${miss}" ]; then
      ok_any=1
      echo "${f}: 節「${head1}」に語が全部ある"
    else
      missing_report="${missing_report} [${head1}: 無い語${miss}]"
    fi
  done
  if [ "${ok_any}" != "1" ]; then
    if [ -z "${missing_report}" ]; then
      echo "NG: ${f} に gekidan status を含む ## 節が無い"
    else
      echo "NG: ${f} の gekidan status を含む節に足りない語がある:${missing_report}"
    fi
    fail=1
  fi
done

# 2) build-tools.sh を含む最初のコードブロックが 0d73000 と同じか
extract() {
  awk '
    /^[ \t]*```/ {
      if (inb) {
        inb = 0
        if (blk ~ /scripts\/build-tools\.sh/) { printf "%s", blk; found = 1; exit }
      } else { inb = 1; blk = "" }
      next
    }
    inb { blk = blk $0 "\n" }
    END { if (!found) exit 3 }
  ' "$1"
}

for f in README.md README.ja.md; do
  [ -f "${f}" ] || continue
  if ! git show "0d73000:${f}" > "${d}/old-${f}" 2>/dev/null; then
    echo "NG: 0d73000 の ${f} が読めない"
    fail=1
    continue
  fi
  if ! extract "${d}/old-${f}" > "${d}/old-block-${f}"; then
    echo "NG: 0d73000 の ${f} に scripts/build-tools.sh を含むコードブロックが無い"
    fail=1
    continue
  fi
  if ! extract "${f}" > "${d}/new-block-${f}"; then
    echo "NG: 今の ${f} に scripts/build-tools.sh を含むコードブロックが無い"
    fail=1
    continue
  fi
  if cmp -s "${d}/old-block-${f}" "${d}/new-block-${f}"; then
    echo "${f}: コードブロックは 0d73000 と同じ"
  else
    diff "${d}/old-block-${f}" "${d}/new-block-${f}"
    echo "NG: ${f} の scripts/build-tools.sh を含む最初のコードブロックが 0d73000 と違う"
    fail=1
  fi
done

# 3) README.md のコードブロックの外にひらがな・カタカナが無いか
if [ -f README.md ]; then
  perl -CSD -ne '
    if (/^[ \t]*```/) { $inb = !$inb; next }
    next if $inb;
    if (/[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) { print "$.: $_" }
  ' README.md > "${d}/kana.txt"
  if [ -s "${d}/kana.txt" ]; then
    cat "${d}/kana.txt"
    first="$(head -n 1 "${d}/kana.txt" | cut -c1-80)"
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある（${first}）"
    fail=1
  else
    echo "README.md: コードブロックの外にひらがな・カタカナは無い"
  fi
fi

exit "${fail}"
