#!/usr/bin/env bash
# daihon-check: daemon-merge-doc-edits/s5-c1
# def-hash: sha256:f6d325e5481ead1f0793e69c89e0533edec4b28c77487b382aa41e8ee13fac58
# Kantoku の README（英語と日本語）の `kantoku auto-fix` の節に、文書だけの直しを聞かずに入れる動きと戻し方が書いてあるかを確かめる。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
command -v perl >/dev/null 2>&1 || { echo "perl が無い" >&2; exit 77; }
for f in "${en}" "${ja}"; do
  [ -f "${f}" ] || { echo "NG: ${f} が無い"; exit 1; }
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# `## ` か `### ` の見出しから次の `## `/`### ` の見出しの手前までを節とし、
# `kantoku auto-fix` を含む節を全部書き出す（コードブロックの中の行は見出しに数えない）。
extract() {
  perl -CSD -ne '
    BEGIN { $inb = 0; $cur = ""; }
    sub flush { print $cur if index($cur, "kantoku auto-fix") >= 0; $cur = ""; }
    if (/^\s*```/) { $inb = !$inb; $cur .= $_; next; }
    if (!$inb && /^(##|###) /) { flush(); $cur = $_; next; }
    $cur .= $_ if $cur ne "";
    END { flush(); }
  ' "$1"
}
extract "${en}" > "${d}/en.txt"
extract "${ja}" > "${d}/ja.txt"

fail=0
[ -s "${d}/en.txt" ] || { echo "NG: ${en} に kantoku auto-fix を含む節が無い"; exit 1; }
[ -s "${d}/ja.txt" ] || { echo "NG: ${ja} に kantoku auto-fix を含む節が無い"; exit 1; }

# 両方の節にある語（そのままの文字列）
for f in en ja; do
  for w in '[auto_merge]' 'doc_edits = false' 'ask_docs' 'skip_marks' 'CLAUDE.md' 'AGENTS.md' '#[ignore'; do
    if ! grep -qF -- "${w}" "${d}/${f}.txt"; then
      echo "NG: ${f} の kantoku auto-fix の節に ${w} が無い"; fail=1
    fi
  done
done

# 日本語の節: 内容（正規表現。perl で UTF-8 として当てる）
has() { # $1=file $2=label $3=perl regex
  if ! perl -CSDA -0777 -ne 'BEGIN { $re = shift @ARGV; } exit(/$re/s ? 0 : 1)' "$3" "$1"; then
    echo "NG: $2"; fail=1
  fi
}
J="${d}/ja.txt"
has "${J}" "日本語の節に、既定の動きが変わったことが無い" '既定の動きが変わ'
has "${J}" "日本語の節に、文書だけの直しを聞かずに入れることが無い" '文書[^\n]*聞かずに'
has "${J}" "日本語の節に、足しただけのテストを聞かずに入れることが無い" '(足しただけ[^\n]*テスト|テスト[^\n]*足しただけ)[^\n]*聞かずに|聞かずに[^\n]*足しただけ'
has "${J}" "日本語の節に、聞かずに dev に入れることが無い" '聞かずに[^\n]*`?dev`?|`dev`[^\n]*聞かずに|判断を待たずに[^\n]*`dev`'
has "${J}" "日本語の節に、フォルダの下の同じ名前にも当たることが無い" 'フォルダの下[^\n]*同じ名前'
has "${J}" "日本語の節に、前からあるテストの関数の中に足した行も聞くことが無い" '前からあるテストの関数の中に足した行[^\n]*聞'
for lang in Rust Python JavaScript TypeScript Go; do
  has "${J}" "日本語の節に、見当を付ける言語 ${lang} が無い" "(見当を付ける言語|見当)[^\\n]*\\b${lang}\\b"
done
has "${J}" "日本語の節に、それでも見分けない止め方が無い" '見分けない止め方'
has "${J}" "日本語の節に、関数の外に印の無い書き方を足す止め方が無い" '関数の外[^\n]*印の無い書き方'
has "${J}" "日本語の節に、テストの設定のファイルで外す止め方が無い" 'テストの設定のファイルで外す'
has "${J}" "日本語の節に、新しく足したファイルで外す止め方が無い" '新しく足したファイルで外す'
has "${J}" "日本語の節に、見当を付けない言語の止め方が無い" '見当を付けない言語'
has "${J}" "日本語の節に、聞かずに入れたことが知らせに出ることが無い" '聞かずに入れたこと[^\n]*(知らせ|notifications\.jsonl)'
has "${J}" "日本語の節に、聞かずに入れたことが kantoku daemon status に出ることが無い" '聞かずに入れたこと[^\n]*kantoku daemon status'

# 英語の節: 同じことを英語で
E="${d}/en.txt"
has "${E}" "英語の節に、既定の動きが変わったことが無い" '(?i)changed in this version'
has "${E}" "英語の節に、文書だけの直しを聞かずに入れることが無い" '(?i)doc[^\n]*without asking'
has "${E}" "英語の節に、足しただけのテストを聞かずに入れることが無い" '(?i)test[^\n]*lines? added without asking|test[^\n]*added[^\n]*without asking'
has "${E}" "英語の節に、聞かずに dev に入れることが無い" '(?i)merges? the fix into `dev`|without asking[^\n]*`dev`|`dev`[^\n]*without asking'
has "${E}" "英語の節に、フォルダの下の同じ名前にも当たることが無い" '(?i)(in any folder|any (sub)?folder|any director)'
has "${E}" "英語の節に、前からあるテストの関数の中に足した行も聞くことが無い" '(?i)lines? added inside (an )?existing test function'
for lang in Rust Python JavaScript TypeScript Go; do
  has "${E}" "英語の節に、見当を付ける言語 ${lang} が無い" "(?i)languages it estimates[^\\n]*\\b${lang}\\b"
done
has "${E}" "英語の節に、それでも見分けない止め方が無い" '(?i)still does not catch'
has "${E}" "英語の節に、関数の外に印の無い書き方を足す止め方が無い" '(?i)outside (existing )?test functions? without any mark'
has "${E}" "英語の節に、テストの設定のファイルで外す止め方が無い" '(?i)test config(uration)? file'
has "${E}" "英語の節に、新しく足したファイルで外す止め方が無い" '(?i)newly added file'
has "${E}" "英語の節に、見当を付けない言語の止め方が無い" '(?i)languages it does not estimate'
has "${E}" "英語の節に、聞かずに入れたことが知らせに出ることが無い" '(?i)merged this way[^\n]*notifications\.jsonl'
has "${E}" "英語の節に、聞かずに入れたことが kantoku daemon status に出ることが無い" '(?i)merged this way[^\n]*kantoku daemon status'

# 英語の README のコードブロックの外の行にひらがな・カタカナが無い
perl -CSD -ne '
  BEGIN { $inb = 0; }
  if (/^\s*```/) { $inb = !$inb; next; }
  print "$.:$_" if !$inb;
' "${en}" | perl -CSD -ne 's/^(\d+):/$1\t/; print' > "${d}/en-outside.txt"
perl -CSD -ne '($n, $t) = split(/\t/, $_, 2); print "$n:$t" if $t =~ /[\x{3040}-\x{30FF}]/' "${d}/en-outside.txt" > "${d}/kana.txt"
if [ -s "${d}/kana.txt" ]; then
  echo "NG: ${en} のコードブロックの外にひらがな・カタカナの行がある（$(head -1 "${d}/kana.txt" | cut -c1-80)）"
  fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
exit 0
