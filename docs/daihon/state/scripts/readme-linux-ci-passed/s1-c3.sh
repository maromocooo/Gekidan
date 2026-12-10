#!/usr/bin/env bash
# daihon-check: readme-linux-ci-passed/s1-c3
# def-hash: sha256:ee378cfda2a198c730287d4b98cd0215e807c7ceaaddb0ff7dc656dabaccca81
# 両方の README の状態の節の 3 つ目の並びで、`watch-on-linux` をインラインコードとして含む項目が残っていて、
# 英語の項目に real Linux machine と fix loop、日本語の項目に 実機の Linux と 修正ループ の文字列があるかを確かめる
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

rc=0

# $1: ファイル, $2: 見出しの行（## つき）, $3: 表示用の名前, $4 以降: 項目にあるはずの文字列
check_one() {
  file="$1"
  heading="$2"
  label="$3"
  shift 3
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
  rm -f "${d}/item.txt"
  # readme-own-project の s1-c1 と同じ数え方で、3 つ目の並びの `watch-on-linux` の項目を取り出す
  LABEL="${label}" OUT="${d}/item.txt" awk '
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
    BEGIN { lab = ENVIRON["LABEL"]; out = ENVIRON["OUT"]; incode = 0; nl = 0; in_list = 0; in_item = 0 }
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
      if (found < 1) {
        print "NG: " lab " の 3 つ目の並びに `watch-on-linux` をインラインコードとして含む項目がない"
        exit 1
      }
      print hit > out
      exit 0
    }
  ' "${d}/section.md" || return 1

  bad=0
  for want in "$@"; do
    if ! grep -F -q -- "${want}" "${d}/item.txt"; then
      echo "NG: ${label} の \`watch-on-linux\` の項目に「${want}」の文字列がない"
      bad=1
    fi
  done
  return "${bad}"
}

check_one README.md "## Project status" "README.md" \
  "real Linux machine" "fix loop" || rc=1
check_one README.ja.md "## いまの段階" "README.ja.md" \
  "実機の Linux" "修正ループ" || rc=1

if [ "${rc}" -ne 0 ]; then
  exit 1
fi
echo "通った: 両方の README の watch-on-linux の項目が残っていて、英語に real Linux machine と fix loop、日本語に 実機の Linux と 修正ループ がある"
exit 0
