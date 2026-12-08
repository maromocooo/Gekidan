#!/usr/bin/env bash
# daihon-check: new-spike-commit/s3-c1
# def-hash: sha256:0190fbc8264b818c1faa80f9fd3e4c88de5238a337cafe653537f15146e06a4a
# README.md と README.ja.md の `gekidan status` を含む節（## の範囲）の、コードブロックの外の
# 箇条書きの項目に、#77 を含み、`gekidan new`・`kantoku spike run`・`prototypes/`・
# `spikes = true`・`.daihon.toml` がインラインコードで出て、commit の語がある項目があるかを見る。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

rc=0
for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    rc=1
    continue
  fi
  # 1) ## の節に分け、`gekidan status` を含む節だけを残す（コードブロックの中の ## は見出しにしない）
  # 2) コードブロックの外の箇条書きの項目を、1 項目 1 行（区切りは \001）にまとめる
  awk '
    function flush_sec() {
      if (sec != "" && index(sec, "gekidan status") > 0) printf "%s", sec
      sec = ""
    }
    {
      line = $0
      if (line ~ /^[ \t]*(```|~~~)/) { infence = !infence; if (insec) sec = sec "\002FENCE\n"; next }
      if (infence) { if (insec) sec = sec "\002CODE\n"; next }
      if (line ~ /^## /) { flush_sec(); insec = 1; sec = line "\n"; next }
      if (line ~ /^# /) { flush_sec(); insec = 0; next }
      if (insec) sec = sec line "\n"
    }
    END { flush_sec() }
  ' "${f}" > "${d}/sec.txt"

  if [ ! -s "${d}/sec.txt" ]; then
    echo "NG: ${f} に gekidan status を含む ## の節が無い"
    rc=1
    continue
  fi

  awk '
    function emit() { if (item != "") print item; item = ""; inl = 0 }
    {
      line = $0
      if (line ~ /^\002(FENCE|CODE)$/) { emit(); next }
      if (line ~ /^#+ /) { emit(); next }
      if (line ~ /^[-*+] / || line ~ /^[0-9]+[.)] /) { emit(); item = line; inl = 1; blank = 0; next }
      if (!inl) next
      if (line ~ /^[ \t]*$/) { blank = 1; next }
      if (blank && line !~ /^[ \t]/) { emit(); next }
      blank = 0
      item = item " " line
    }
    END { emit() }
  ' "${d}/sec.txt" > "${d}/items.txt"

  # 各項目について、インラインコードの中身と、コードの外の文を分けて調べる
  awk '
    function spans(s,   out, i, c, n, j, open, buf, prose) {
      out = "\001"; prose = ""; i = 1; n = length(s)
      while (i <= n) {
        c = substr(s, i, 1)
        if (c == "`") {
          j = i; while (j <= n && substr(s, j, 1) == "`") j++
          tick = substr(s, i, j - i)
          k = index(substr(s, j), tick)
          if (k > 0) {
            buf = substr(s, j, k - 1)
            gsub(/^ /, "", buf); gsub(/ $/, "", buf)
            out = out buf "\001"
            i = j + k - 1 + length(tick)
            continue
          }
          prose = prose tick; i = j; continue
        }
        prose = prose c; i++
      }
      PROSE = prose
      return out
    }
    BEGIN { found = 0; need[1] = "gekidan new"; need[2] = "kantoku spike run"; need[3] = "prototypes/"; need[4] = "spikes = true"; need[5] = ".daihon.toml" }
    {
      if (index($0, "#77") == 0) next
      n77++
      sp = spans($0)
      miss = ""
      for (q = 1; q <= 5; q++) if (index(sp, "\001" need[q] "\001") == 0) miss = miss " [" need[q] "]"
      p = " " PROSE " "
      if (p !~ /[^A-Za-z][Cc]ommit(s|ted|ting)?[^A-Za-z]/) miss = miss " [commit の語]"
      if (miss == "") { found = 1 } else { last = miss }
    }
    END {
      if (found) exit 0
      if (n77 == 0) { print "no77"; exit 1 }
      print "missing" last
      exit 1
    }
  ' "${d}/items.txt" > "${d}/res.txt"
  r=$?
  if [ "${r}" -ne 0 ]; then
    res="$(cat "${d}/res.txt")"
    case "${res}" in
      no77) echo "NG: ${f} の gekidan status の節に #77 を含む箇条書きの項目が無い" ;;
      *) echo "NG: ${f} の #77 の項目に足りないもの: ${res#missing}" ;;
    esac
    rc=1
  fi
done

exit "${rc}"
