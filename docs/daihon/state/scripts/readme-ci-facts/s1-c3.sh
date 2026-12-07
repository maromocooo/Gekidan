#!/usr/bin/env bash
# daihon-check: readme-ci-facts/s1-c3
# def-hash: sha256:0b862e67c1cf32ebbcfcf66353294db01472478006a04b01880925d93f7047c5
# 両方の README の 3 つ目の並びの、`watch-on-linux` の項目を文に分け、
# `linux-ci-pass` を挙げる文がまだ通っていないと読めるかを確かめる
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# バイト単位で扱う（日本語の 。 もバイト列として探す）
export LC_ALL=C

check_one() {
  file="$1"
  heading="$2"
  lang="$3"

  if [ ! -f "${file}" ]; then
    echo "NG: ${file} がありません"
    return 1
  fi

  awk -v h="${heading}" '
    $0 == h || $0 ~ ("^" h "[[:space:]]+$") { f = 1; next }
    f && /^## / { exit }
    f { print }
  ' "${file}" > "${d}/section.md"

  if [ ! -s "${d}/section.md" ]; then
    echo "NG: ${file} に ${heading} の節が見つかりません"
    return 1
  fi

  awk -v file="${file}" -v lang="${lang}" '
    function close_item() {
      if (in_item) { items[nl, ni] = cur; in_item = 0; cur = "" }
    }
    function close_list() {
      close_item()
      if (in_list) { counts[nl] = ni; in_list = 0 }
    }
    function has_span(s, w,    t, c) {
      t = s
      while (match(t, /`[^`]+`/)) {
        c = substr(t, RSTART + 1, RLENGTH - 2)
        if (c == w) return 1
        t = substr(t, RSTART + RLENGTH)
      }
      return 0
    }
    # 文の区切りの位置（区切りの最後のバイトの位置）。無ければ 0
    # is_last: この地の文の切れ端が項目の終わりまで続くとき 1
    function find_delim(t, is_last,    i, n, ch, nx) {
      if (lang == "ja") {
        i = index(t, "\343\200\202")
        if (i > 0) return i + 2
        return 0
      }
      n = length(t)
      for (i = 1; i <= n; i++) {
        ch = substr(t, i, 1)
        if (ch != ".") continue
        if (i == n) {
          if (is_last) return i
          continue
        }
        nx = substr(t, i + 1, 1)
        if (nx ~ /[[:space:]]/) return i
      }
      return 0
    }
    # 項目 s を、インラインコードの外の区切りで文に分け、sent[1..] に入れる。文の数を返す
    function split_sentences(s,    ns, curs, rest, txt, code, p, last, tail) {
      ns = 0; curs = ""; rest = s
      while (length(rest) > 0) {
        if (match(rest, /`[^`]+`/)) {
          txt = substr(rest, 1, RSTART - 1)
          code = substr(rest, RSTART, RLENGTH)
          rest = substr(rest, RSTART + RLENGTH)
        } else {
          txt = rest; code = ""; rest = ""
        }
        last = (code == "" && rest == "") ? 1 : 0
        while ((p = find_delim(txt, last)) > 0) {
          curs = curs substr(txt, 1, p)
          sent[++ns] = curs
          curs = ""
          txt = substr(txt, p + 1)
        }
        curs = curs txt code
      }
      tail = curs
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", tail)
      if (tail != "") sent[++ns] = curs
      return ns
    }
    BEGIN { incode = 0; nl = 0; in_list = 0; in_item = 0; cur = "" }
    /^[[:space:]]*(```|~~~)/ { close_list(); incode = !incode; next }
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
      if (nl < 3) { print "NG: " file " のコードブロックの外の箇条書きの並びが " nl " 個で、3 つ目がありません"; exit 1 }
      hit = 0; it = ""
      for (i = 1; i <= counts[3]; i++) {
        if (has_span(items[3, i], "watch-on-linux")) { hit++; it = items[3, i] }
      }
      if (hit < 1) { print "NG: " file " の 3 つ目の並びに `watch-on-linux` をインラインコードとして含む項目がありません"; exit 1 }
      if (lang == "ja") {
        want = "\343\201\276\343\201\240\351\200\232\343\201\243\343\201\246\343\201\204\343\201\252\343\201\204"
        old = "CI \343\201\256\347\265\220\346\236\234\343\201\257\343\202\267\343\203\212\343\203\252\343\202\252 `linux-ci-pass` \343\201\247\347\242\272\343\201\213\343\202\201\343\202\213\343\200\202"
        wantlabel = "まだ通っていない"
      } else {
        want = "not pass yet"
        old = "The CI results are checked by the scenario `linux-ci-pass`."
        wantlabel = "not pass yet"
      }
      bad = 0
      ns = split_sentences(it)
      found = 0
      for (k = 1; k <= ns; k++) {
        if (!has_span(sent[k], "linux-ci-pass")) continue
        found++
        if (!index(sent[k], want)) {
          print "NG: " file " の `linux-ci-pass` を挙げる文に " wantlabel " がありません: " sent[k]
          bad = 1
        }
      }
      if (found == 0) {
        print "NG: " file " の `watch-on-linux` の項目に、`linux-ci-pass` をインラインコードとして含む文がありません"
        bad = 1
      }
      if (index(it, old)) {
        print "NG: " file " の `watch-on-linux` の項目に、前の文 " old " が残っています"
        bad = 1
      }
      exit bad
    }
  ' "${d}/section.md"
}

rc=0
check_one README.md "## Project status" en || rc=1
check_one README.ja.md "## いまの段階" ja || rc=1

if [ "${rc}" -ne 0 ]; then
  exit 1
fi
echo "通った: 両方の README で linux-ci-pass を挙げる文はまだ通っていないと書いてあり、前の文は残っていない"
exit 0
