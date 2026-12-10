#!/usr/bin/env bash
# daihon-check: readme-linux-ci-passed/s1-c2
# def-hash: sha256:fcfa21cd60f291496788436eca793b804e26585700b86d148d15966184038f0a
# 両方の README の状態の節の 3 つ目の並びで、`watch-on-linux` をインラインコードとして含む項目の、
# インラインコードの外の文に、根拠が人の確認ではないことと、道具は run を確かめていないことの文字列があるかを確かめる
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

rc=0

# $1: ファイル, $2: 見出しの行（## つき）, $3: 表示用の名前, $4 以降: インラインコードの外にあるはずの文字列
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
  # readme-own-project の s1-c1 と同じ数え方で、3 つ目の並びの `watch-on-linux` の項目を取り出し、
  # インラインコードの外の文だけを書き出す
  LABEL="${label}" awk '
    function has_span(s, want,   n, parts, i) {
      n = split(s, parts, "`")
      for (i = 2; i <= n; i += 2) {
        if (i < n && parts[i] == want) return 1
      }
      return 0
    }
    function outside(s,   n, parts, i, out) {
      n = split(s, parts, "`")
      out = ""
      for (i = 1; i <= n; i++) {
        # 奇数番目はインラインコードの外。閉じていない最後の ` の後ろも外として扱う
        if (i % 2 == 1 || i == n) out = out parts[i]
        else out = out " "
      }
      return out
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
      print outside(hit) > "/dev/stderr"
      exit 0
    }
  ' "${d}/section.md" 2> "${d}/outside.txt" || return 1

  bad=0
  for want in "$@"; do
    if ! grep -F -q -- "${want}" "${d}/outside.txt"; then
      echo "NG: ${label} の \`watch-on-linux\` の項目の、インラインコードの外の文に「${want}」がない"
      bad=1
    fi
  done
  return "${bad}"
}

check_one README.md "## Project status" "README.md" \
  "not a check by a person" "does not check the runs" || rc=1
check_one README.ja.md "## いまの段階" "README.ja.md" \
  "人の確認ではない" "道具は run を確かめていない" || rc=1

if [ "${rc}" -ne 0 ]; then
  exit 1
fi
echo "通った: 両方の README の watch-on-linux の項目のインラインコードの外に、人の確認ではないことと道具は run を確かめていないことの文字列がある"
exit 0
