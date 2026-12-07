#!/usr/bin/env bash
# daihon-check: readme-ci-facts/s1-c1
# def-hash: sha256:f30b7afae7f912b4e9fa1768d6e0d505c24178e5b3a1b41c4a71f92e8219f496
# README.md の ## Project status の節の 3 つ目の並びの、`watch-on-linux` を含む項目を確かめる
set -u

if [ ! -f README.md ]; then
  echo "NG: README.md がありません"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 節を切り出す（見出しの行から、次の ## 見出しの手前まで）
awk '
  /^## Project status[[:space:]]*$/ { f = 1; next }
  f && /^## / { exit }
  f { print }
' README.md > "${d}/section.md"

if [ ! -s "${d}/section.md" ]; then
  echo "NG: README.md に ## Project status の節が見つかりません"
  exit 1
fi

awk '
  function close_item() {
    if (in_item) { items[nl, ni] = cur; in_item = 0; cur = "" }
  }
  function close_list() {
    close_item()
    if (in_list) { counts[nl] = ni; in_list = 0 }
  }
  # 項目 s にインラインコード（中身がちょうど w）があれば 1
  function has_span(s, w,    t, c) {
    t = s
    while (match(t, /`[^`]+`/)) {
      c = substr(t, RSTART + 1, RLENGTH - 2)
      if (c == w) return 1
      t = substr(t, RSTART + RLENGTH)
    }
    return 0
  }
  # `cargo test` は、中身が cargo test か cargo test で始まるインラインコードを認める
  function has_cargo_test(s,    t, c) {
    t = s
    while (match(t, /`[^`]+`/)) {
      c = substr(t, RSTART + 1, RLENGTH - 2)
      if (c == "cargo test" || index(c, "cargo test ") == 1) return 1
      t = substr(t, RSTART + RLENGTH)
    }
    return 0
  }
  BEGIN { incode = 0; nl = 0; in_list = 0; in_item = 0; cur = "" }
  /^[[:space:]]*(```|~~~)/ {
    close_list()
    incode = !incode
    next
  }
  incode { next }
  {
    line = $0
    if (line ~ /^- /) {
      if (!in_list) { nl++; ni = 0; in_list = 1 }
      close_item()
      ni++; in_item = 1; cur = line
    } else if (line ~ /^[[:space:]]*$/) {
      close_list()
    } else if (in_list && line ~ /^[[:space:]]+[^[:space:]]/) {
      # 入れ子の項目や続きの行は、親の項目に含める
      cur = cur " " line
    } else {
      close_list()
    }
  }
  END {
    close_list()
    if (nl < 3) { print "NG: コードブロックの外の箇条書きの並びが " nl " 個で、3 つ目がありません"; exit 1 }
    hit = 0; it = ""
    for (i = 1; i <= counts[3]; i++) {
      if (has_span(items[3, i], "watch-on-linux")) { hit++; it = items[3, i] }
    }
    if (hit != 1) { print "NG: 3 つ目の並びで `watch-on-linux` をインラインコードとして含む項目が " hit " 個です（1 個のはず）"; exit 1 }
    bad = 0
    if (!has_span(it, "linux-ci-pass")) { print "NG: その項目に `linux-ci-pass` がインラインコードとして出ていません"; bad = 1 }
    if (!has_span(it, "gekidan")) { print "NG: その項目に `gekidan` がインラインコードとして出ていません"; bad = 1 }
    if (!has_cargo_test(it)) { print "NG: その項目に `cargo test` がインラインコードとして出ていません"; bad = 1 }
    n = split("Daihon|Sakka|Kantoku|Quick start", ws, "|")
    for (k = 1; k <= n; k++) {
      if (!index(it, ws[k])) { print "NG: その項目に " ws[k] " の語がありません"; bad = 1 }
    }
    if (index(it, "builds, tests and the Quick start do pass")) {
      print "NG: その項目に builds, tests and the Quick start do pass の文字列が残っています"; bad = 1
    }
    exit bad
  }
' "${d}/section.md"
rc=$?

if [ "${rc}" -ne 0 ]; then
  exit 1
fi
echo "通った: README.md の 3 つ目の並びの watch-on-linux の項目は期待どおり"
exit 0
