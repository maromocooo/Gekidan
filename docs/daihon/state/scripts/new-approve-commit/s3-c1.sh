#!/usr/bin/env bash
# daihon-check: new-approve-commit/s3-c1
# def-hash: sha256:b7c8215e0b72b394146c558ef35a1d30682631fc46740dd584fb6ef43f298e8a
# README.md と README.ja.md の `gekidan status` を含む `## ` 節で、
# コードブロックの外の箇条書きの項目に #69 の項目があり、
# `gekidan new`・`daihon approve persona`・`daihon/state/approvals.json`・`approvals = true`
# がインラインコードとして出ていて、commit と clone の語があるかを見る。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

check_file() {
  f="$1"
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    return 1
  fi
  # 1) `## ` 節に分け、`gekidan status` を含む節だけを取り出す（コードブロックの中の見出しは数えない）
  # 2) その節の、コードブロックの外の箇条書きの項目を 1 項目 1 行にまとめる
  awk '
    function flush_sec() {
      if (sec != "" && index(sec, "gekidan status") > 0) printf "%s", sec
      sec = ""
    }
    BEGIN { infence = 0; sec = "" }
    {
      line = $0
      if (line ~ /^[ \t]*(```|~~~)/) { infence = !infence; sec = sec "\001FENCE\n"; next }
      if (!infence && line ~ /^## /) { flush_sec() }
      if (infence) { sec = sec "\001CODE\n"; next }
      sec = sec line "\n"
    }
    END { flush_sec() }
  ' "${f}" > "${d}/sec.txt"

  if [ ! -s "${d}/sec.txt" ]; then
    echo "NG: ${f} に gekidan status を含む ## 節が無い"
    return 1
  fi

  awk '
    function emit() { if (item != "") print item; item = "" }
    BEGIN { item = "" }
    {
      line = $0
      if (line == "\001FENCE" || line == "\001CODE") { next }
      if (line ~ /^(#+ )/) { emit(); next }
      if (line ~ /^([-*+]|[0-9]+[.)])[ \t]/) { emit(); item = line; next }
      if (line ~ /^[ \t]+[^ \t]/) { if (item != "") item = item " " line; next }
      if (line ~ /^[ \t]*$/) { next }
      emit()
    }
    END { emit() }
  ' "${d}/sec.txt" > "${d}/items.txt"

  awk '
    function has_code(text, want,    n, parts, i) {
      n = split(text, parts, "`")
      for (i = 2; i <= n; i += 2) {
        if (index(parts[i], want) > 0) return 1
      }
      return 0
    }
    BEGIN { found69 = 0; ok = 0; miss = "" }
    index($0, "#69") > 0 {
      found69 = 1
      m = ""
      if (!has_code($0, "gekidan new")) m = m " `gekidan new`"
      if (!has_code($0, "daihon approve persona")) m = m " `daihon approve persona`"
      if (!has_code($0, "daihon/state/approvals.json")) m = m " `daihon/state/approvals.json`"
      if (!has_code($0, "approvals = true")) m = m " `approvals = true`"
      if (index($0, "commit") == 0) m = m " commit"
      if (index($0, "clone") == 0) m = m " clone"
      if (m == "") { ok = 1 } else if (miss == "") { miss = m }
    }
    END {
      if (ok) { print "OK"; exit 0 }
      if (!found69) { print "NO69"; exit 0 }
      print "MISS" miss
    }
  ' "${d}/items.txt" > "${d}/res.txt"

  res="$(cat "${d}/res.txt")"
  case "${res}" in
    OK) echo "${f}: #69 の項目に必要なコードの名前と語がそろっている"; return 0 ;;
    NO69) echo "NG: ${f} の gekidan status の節に #69 を含む箇条書きの項目が無い"; return 1 ;;
    MISS*) echo "NG: ${f} の #69 の項目に足りないもの:${res#MISS}"; return 1 ;;
    *) echo "NG: ${f} の判定が読めない（${res}）"; return 1 ;;
  esac
}

rc=0
check_file README.md || rc=1
check_file README.ja.md || rc=1
exit "${rc}"
