#!/usr/bin/env bash
# daihon-check: readme-ci-facts/s1-c4
# def-hash: sha256:37eb6e9a3b31263be426c1a123baee9e46db012ffffe0f7dc9ba435f9bcc3e5b
# 両方の README の 3 つ目の並びの、`watch-on-linux` を含む項目に、Kantoku の 3 つのクレートがあり、古い文が無いことを確かめる
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

# check_readme <ファイル> <見出し> <無いはずの文字列1> <無いはずの文字列2>
check_readme() {
  file="$1"
  heading="$2"
  bad1="$3"
  bad2="$4"

  if [ ! -f "${file}" ]; then
    echo "NG: ${file} がありません"
    return 1
  fi

  # 節を切り出す（見出しの行から、次の ## 見出しの手前まで）
  awk -v h="${heading}" '
    $0 == h || $0 ~ ("^" h "[[:space:]]+$") { f = 1; next }
    f && /^## / { exit }
    f { print }
  ' "${file}" > "${d}/section.md"

  if [ ! -s "${d}/section.md" ]; then
    echo "NG: ${file} に ${heading} の節が見つかりません"
    return 1
  fi

  awk -v file="${file}" -v bad1="${bad1}" -v bad2="${bad2}" '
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
      if (nl < 3) { print "NG: " file " のコードブロックの外の箇条書きの並びが " nl " 個で、3 つ目がありません"; exit 1 }
      hit = 0; it = ""
      for (i = 1; i <= counts[3]; i++) {
        if (has_span(items[3, i], "watch-on-linux")) { hit++; it = it " " items[3, i] }
      }
      if (hit == 0) { print "NG: " file " の 3 つ目の並びに `watch-on-linux` をインラインコードとして含む項目がありません"; exit 1 }
      bad = 0
      n = split("kantoku-cli|kantoku-core|kantoku-judge", ws, "|")
      for (k = 1; k <= n; k++) {
        if (!has_span(it, ws[k])) { print "NG: " file " の watch-on-linux の項目に `" ws[k] "` がインラインコードとして出ていません"; bad = 1 }
      }
      if (index(it, bad1)) { print "NG: " file " の watch-on-linux の項目に「" bad1 "」の文字列が残っています"; bad = 1 }
      if (index(it, bad2)) { print "NG: " file " の watch-on-linux の項目に「" bad2 "」の文字列が残っています"; bad = 1 }
      exit bad
    }
  ' "${d}/section.md"
}

check_readme README.md "## Project status" \
  "its tests are not run in CI" \
  "asks for Kantoku's tests to run in CI" || fail=1

check_readme README.ja.md "## いまの段階" \
  "テストは CI で走らせていない" \
  "Kantoku のテストも CI で走らせることを求めている" || fail=1

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "通った: 両方の README の watch-on-linux の項目に kantoku-cli・kantoku-core・kantoku-judge があり、古い文は無い"
exit 0
