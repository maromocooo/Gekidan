#!/usr/bin/env bash
# daihon-check: readme-ci-facts/s2-c1
# def-hash: sha256:f8018cd1306e6fc129ef99f46814baf58d637013f2dc60317ed31f3cbcff0842
# README.md の ## Project status と README.ja.md の ## いまの段階 の、3 つ目の並びの 2026-12-07 の項目を確かめる
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 引数: ファイル名, 見出しの文字列（## のあと）
check_one() {
  file="$1"
  heading="$2"

  if [ ! -f "${file}" ]; then
    echo "NG: ${file} がありません"
    return 1
  fi

  # 節を切り出す（見出しの行から、次の ## 見出しの手前まで）
  awk -v h="## ${heading}" '
    { line = $0; sub(/[[:space:]]+$/, "", line) }
    !f && line == h { f = 1; next }
    f && /^## / { exit }
    f { print }
  ' "${file}" > "${d}/section.md"

  if [ ! -s "${d}/section.md" ]; then
    echo "NG: ${file} に ## ${heading} の節が見つかりません"
    return 1
  fi

  awk -v fname="${file}" '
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
      if (nl < 3) { print "NG: " fname " の節で、コードブロックの外の箇条書きの並びが " nl " 個で、3 つ目がありません"; exit 1 }
      hit = 0; it = ""
      for (i = 1; i <= counts[3]; i++) {
        if (index(items[3, i], "2026-12-07")) { hit++; it = items[3, i] }
      }
      if (hit != 1) { print "NG: " fname " の 3 つ目の並びで 2026-12-07 を含む項目が " hit " 個です（1 個のはず）"; exit 1 }
      bad = 0
      n = split("run_time|owner_decision|agent_limit|runs_per_day", ws, "|")
      for (k = 1; k <= n; k++) {
        if (!has_span(it, ws[k])) { print "NG: " fname " の 2026-12-07 の項目に `" ws[k] "` がインラインコードとして出ていません"; bad = 1 }
      }
      exit bad
    }
  ' "${d}/section.md"
}

rc=0
check_one README.md "Project status" || rc=1
check_one README.ja.md "いまの段階" || rc=1

if [ "${rc}" -ne 0 ]; then
  exit 1
fi
echo "通った: 両方の README の 3 つ目の並びの 2026-12-07 の項目に run_time・owner_decision・agent_limit・runs_per_day のインラインコードがある"
exit 0
