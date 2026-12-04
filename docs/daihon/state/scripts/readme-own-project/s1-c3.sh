#!/usr/bin/env bash
# daihon-check: readme-own-project/s1-c3
# def-hash: sha256:d79cd4e61e831e7ca490ca9c1c8f03ba055813026f52f75868e9d05d5aba049f
# README.md の Project status の 2 つ目の並びの 2026-12-04 の項目と、Quick start の次の節の最後の項目に
# maintainer の語があり、person の語が無いことを確かめる（大文字と小文字は区別しない）
set -u

if [ ! -f README.md ]; then
  echo "README.md がありません" >&2
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# Project status の節
awk '
  /^## Project status[[:space:]]*$/ { f = 1; next }
  f && /^## / { exit }
  f { print }
' README.md > "${d}/status.md"

# Quick start の次の ## 見出しの節
awk '
  /^## / {
    if (g) exit
    if (q) { g = 1; next }
    if ($0 ~ /^## Quick start/) { q = 1; next }
  }
  g { print }
' README.md > "${d}/own.md"

if [ ! -s "${d}/status.md" ]; then echo "NG: ## Project status の節が見つかりません" >&2; exit 1; fi
if [ ! -s "${d}/own.md" ]; then echo "NG: ## Quick start の次の節が見つかりません" >&2; exit 1; fi

# コードブロックの外の箇条書きを、並びごとに「並び番号<TAB>項目」の形で出す（s1-c1 と同じ数え方）
lists() {
  awk '
    function close_item() { if (in_item) { print nl "\t" cur; in_item = 0; cur = "" } }
    function close_list() { close_item(); in_list = 0 }
    BEGIN { incode = 0; nl = 0; in_list = 0; in_item = 0 }
    /^[[:space:]]*(```|~~~)/ { close_list(); incode = !incode; next }
    incode { next }
    {
      line = $0
      if (line ~ /^- /) {
        if (!in_list) { nl++; in_list = 1 }
        close_item(); in_item = 1; cur = line
      } else if (line ~ /^[[:space:]]*$/) {
        close_list()
      } else if (in_list && line ~ /^[[:space:]]+[^[:space:]]/) {
        cur = cur " " line
      } else {
        close_list()
      }
    }
    END { close_list() }
  ' "$1"
}

lists "${d}/status.md" > "${d}/status-items.tsv"
lists "${d}/own.md" > "${d}/own-items.tsv"

awk -F '\t' '$1 == 2 && index($0, "2026-12-04") { sub(/^[^\t]*\t/, ""); print }' "${d}/status-items.tsv" > "${d}/a.txt"
tail -n 1 "${d}/own-items.tsv" | sed 's/^[^	]*	//' > "${d}/b.txt"

rc=0
check() {
  # $1: 名前, $2: 項目のファイル
  if [ ! -s "$2" ]; then
    echo "NG: $1: 項目が見つかりません"
    rc=1
    return
  fi
  while IFS= read -r item; do
    low="$(printf '%s' "${item}" | tr '[:upper:]' '[:lower:]')"
    if printf '%s' "${low}" | grep -Eq '(^|[^a-z])maintainers?([^a-z]|$)'; then
      echo "ok: $1: maintainer あり"
    else
      echo "NG: $1: maintainer の語がありません: ${item}"
      rc=1
    fi
    if printf '%s' "${low}" | grep -Eq '(^|[^a-z])persons?([^a-z]|$)'; then
      echo "NG: $1: person の語があります: ${item}"
      rc=1
    else
      echo "ok: $1: person なし"
    fi
  done < "$2"
}

check "Project status の 2 つ目の並びの 2026-12-04 の項目" "${d}/a.txt"
check "Quick start の次の節の最後の項目" "${d}/b.txt"

if [ "${rc}" -ne 0 ]; then
  echo "落ちた: maintainer / person の書き方が期待に合いません" >&2
  exit 1
fi
echo "通った: どちらの項目にも maintainer があり、person が無い"
exit 0
