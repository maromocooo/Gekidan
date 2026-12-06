#!/usr/bin/env bash
# daihon-check: dev-everywhere/s3-c2
# def-hash: sha256:7aa5d0394b0947c77cb70a5c195850760e05a13bbc43da6b06072965a67c8d3a
# CLAUDE.md の「## リポジトリとブランチ」の節で、表の「普段のブランチ」が 4 行とも dev で、
# 箇条書きに dev で作業する決まり（main の扱い・作業ブランチ・サブモジュールの指す先）が読めるかを確かめる。
set -u
export LC_ALL=C

if [ ! -f CLAUDE.md ]; then
  echo "NG: CLAUDE.md が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
sec="${d}/section.md"

awk '/^## リポジトリとブランチ[[:space:]]*$/ { f = 1; print; next }
     f && /^## / { exit }
     f { print }' CLAUDE.md > "${sec}"

if [ ! -s "${sec}" ]; then
  echo "NG: CLAUDE.md に「## リポジトリとブランチ」の節が無い"
  exit 1
fi

rc=0

# 表: 「普段のブランチ」の列の位置を見出しの行から求め、4 行の値を取る
for repo in Gekidan Daihon Sakka Kantoku; do
  val="$(awk -F'|' -v repo="${repo}" '
    /^\|/ {
      if (col == 0) {
        for (i = 2; i < NF; i++) if (index($i, "普段のブランチ") > 0) col = i
        next
      }
      if (index($2, repo) > 0) {
        v = $col
        gsub(/[ `]/, "", v)
        print v
        exit
      }
    }' "${sec}")"
  if [ -z "${val}" ]; then
    echo "NG: 表に ${repo} の行（または「普段のブランチ」の列）が無い"
    rc=1
  elif [ "${val}" != "dev" ]; then
    echo "NG: 表の ${repo} の「普段のブランチ」が dev ではなく ${val}"
    rc=1
  fi
done

# 箇条書き
grep -E '^[[:space:]]*- ' "${sec}" > "${d}/bullets.md"

check() {
  # $1: 説明, $2: 正規表現（1 つの箇条書きの中で）
  if ! grep -Eq -- "$2" "${d}/bullets.md"; then
    echo "NG: 箇条書きに「$1」が読めない"
    rc=1
  fi
}

check "4 つのリポジトリとも dev で作業する" '4 つのリポジトリとも `dev` で作業'
check "main は公開して案内した状態を指す" '`main` は.*公開して案内した状態を指す'
check "main に入れるのは区切りごと" '`main` に入れるのは.*区切りごと'
check "毎回オーナーの OK をもらう" '区切りごと.*毎回オーナーの OK をもらう'
check "とりまとめ役もデーモンも自分の判断では main に入れない" 'とりまとめ役もデーモンも.*自分の判断では.*`main` に入れない'
check "入れ方は早送りだけ" '入れ方は.*早送りだけ'
check "作業ブランチはどのリポジトリでも dev から切って dev に merge する" '作業ブランチは.*どのリポジトリでも.*`dev` から切って.*`dev` に merge'
check "Gekidan の main は初めての人が clone する入口" 'Gekidan の `main` は.*初めての人が clone する入口'
check "Gekidan の main のサブモジュールはそれぞれの main と同じ commit を指す" 'Gekidan の `main` のサブモジュールは.*それぞれの `main`.*同じ commit を指す'
check "Gekidan の dev のサブモジュールはほかの 3 つの dev の先頭を指してよい" 'Gekidan の `dev` のサブモジュールは.*`dev` の先頭を指してよい'
check "指してよいのは判定が「merge してよい」で CI も通った commit だけ" '指してよいのは.*判定が「merge してよい」.*CI も通った commit だけ'

exit "${rc}"
