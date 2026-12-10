#!/usr/bin/env bash
# daihon-check: readme-linux-ci-passed/s1-c1
# def-hash: sha256:e9bfeb7a7e3afcdbfcb7856e990a49993e1e5a1e148e6055c33291432be5810b
# 両方の README の状態の節の 3 つ目の並びで、`watch-on-linux` を含む項目が 1 つあり、
# `linux-ci-pass` と `daihon ci record` がどちらもインラインコードとして出ていることを確かめる
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

rc=0

# $1: ファイル, $2: 見出しの行（## つき）, $3: 表示用の名前
check_one() {
  file="$1"
  heading="$2"
  label="$3"
  if [ ! -f "${file}" ]; then
    echo "NG: ${file} がありません"
    return 1
  fi
  HEADING="${heading}" awk '
    BEGIN { h = ENVIRON["HEADING"] }
    !f && $0 == h { f = 1; next }
    !f && index($0, h) == 1 && substr($0, length(h) + 1) ~ /^[[:space:]]*$/ { f = 1; next }
    f && /^## / { exit }
    f { print }
  ' "${file}" > "${d}/section.md"
  if [ ! -s "${d}/section.md" ]; then
    echo "NG: ${file} に「${heading}」の節が見つかりません"
    return 1
  fi
  LABEL="${label}" awk '
    # インラインコードの中身に want とちょうど同じものがあるか
    function has_span(s, want,   n, parts, i) {
      n = split(s, parts, "`")
      for (i = 2; i <= n; i += 2) {
        if (i < n && parts[i] == want) return 1
      }
      return 0
    }
    function close_item() {
      if (in_item) { items[nl, ni] = cur; in_item = 0; cur = "" }
    }
    function close_list() {
      close_item()
      if (in_list) { counts[nl] = ni; in_list = 0 }
    }
    BEGIN { lab = ENVIRON["LABEL"]; incode = 0; nl = 0; in_list = 0; in_item = 0 }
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
      if (nl < 3) {
        print "NG: " lab " の節の並びが " nl " つしかなく、3 つ目の並びがない"
        exit 1
      }
      found = 0; hit = ""
      for (i = 1; i <= counts[3]; i++) {
        if (has_span(items[3, i], "watch-on-linux")) { found++; hit = items[3, i] }
      }
      if (found != 1) {
        print "NG: " lab " の 3 つ目の並びで `watch-on-linux` をインラインコードとして含む項目が " found " 個（1 個のはず）"
        exit 1
      }
      bad = 0
      if (!has_span(hit, "linux-ci-pass")) {
        print "NG: " lab " の `watch-on-linux` の項目に `linux-ci-pass` がインラインコードとして出ていない"
        bad = 1
      }
      if (!has_span(hit, "daihon ci record")) {
        print "NG: " lab " の `watch-on-linux` の項目に `daihon ci record` がインラインコードとして出ていない"
        bad = 1
      }
      exit bad
    }
  ' "${d}/section.md"
}

check_one README.md "## Project status" "README.md" || rc=1
check_one README.ja.md "## いまの段階" "README.ja.md" || rc=1

if [ "${rc}" -ne 0 ]; then
  exit 1
fi
echo "通った: 両方の README の watch-on-linux の項目に linux-ci-pass と daihon ci record がインラインコードとして出ている"
exit 0
