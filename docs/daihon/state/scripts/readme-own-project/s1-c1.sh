#!/usr/bin/env bash
# daihon-check: readme-own-project/s1-c1
# def-hash: sha256:f7f1a7d26b35977e4a199defba79723fe914744f1d22b354e609b4875b8104ac
# README.md の ## Project status の節の、コードブロック・3 つの箇条書きの並び・名前と日付を確かめる
set -u

if [ ! -f README.md ]; then
  echo "README.md がありません" >&2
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
  echo "## Project status の節が見つかりません" >&2
  exit 1
fi

awk '
  function has_code(s) { return s ~ /`[^`]+`/ }
  function close_item() {
    if (in_item) { items[nl, ni] = cur; in_item = 0; cur = "" }
  }
  function close_list() {
    close_item()
    if (in_list) { counts[nl] = ni; in_list = 0 }
  }
  BEGIN { incode = 0; nblocks = 0; nl = 0; in_list = 0; in_item = 0; lastne = ""; outside = "" }
  /^[[:space:]]*(```|~~~)/ {
    close_list()
    if (!incode) { incode = 1; nblocks++ } else { incode = 0 }
    next
  }
  incode {
    if (nblocks == 1 && index($0, "daihon status") > 0) first_has_status = 1
    next
  }
  {
    line = $0
    outside = outside "\n" line
    if (line ~ /^- /) {
      if (!in_list) {
        nl++; ni = 0; in_list = 1
        before[nl] = lastne
      }
      close_item()
      ni++; in_item = 1; cur = line
    } else if (line ~ /^[[:space:]]*$/) {
      close_list()
    } else if (in_list && line ~ /^[[:space:]]+[^[:space:]]/) {
      # 入れ子の項目や続きの行は、親の項目に含める（項目としては数えない）
      cur = cur " " line
    } else {
      close_list()
    }
    if (line !~ /^[[:space:]]*$/) lastne = line
  }
  END {
    close_list()
    bad = 0
    if (!first_has_status) { print "NG: first code block has no daihon status line"; bad = 1 }
    if (nl != 3) {
      print "NG: number of lists outside code blocks is " nl " (want 3)"
      bad = 1
    }
    for (l = 1; l <= nl; l++) {
      c = counts[l]
      print "info: list " l " has " c " items"
      for (i = 1; i <= c; i++) {
        if (!has_code(items[l, i])) { print "NG: list " l " item " i " has no inline code"; bad = 1 }
      }
    }
    if (nl >= 1 && (counts[1] < 2 || counts[1] > 3)) { print "NG: list 1 item count " counts[1] " (want 2-3)"; bad = 1 }
    if (nl >= 2 && (counts[2] < 1 || counts[2] > 3)) { print "NG: list 2 item count " counts[2] " (want 1-3)"; bad = 1 }
    if (nl >= 3 && (counts[3] < 2 || counts[3] > 3)) { print "NG: list 3 item count " counts[3] " (want 2-3)"; bad = 1 }
    if (nl >= 2) {
      if (index(before[2], "Tried once by hand:") != 1) {
        print "NG: line before list 2 does not start with Tried once by hand: (got: " before[2] ")"
        bad = 1
      }
      ok2 = 0
      for (i = 1; i <= counts[2]; i++) {
        s = items[2, i]
        if (index(s, "`write-script`") && index(s, "`review-changes`") && index(s, "2026-12-04") && index(s, "macOS") && index(s, "Claude Code")) ok2 = 1
      }
      if (!ok2) { print "NG: no item in list 2 has `write-script`, `review-changes`, 2026-12-04, macOS and Claude Code together"; bad = 1 }
    }
    if (nl >= 3) {
      all3 = ""
      for (i = 1; i <= counts[3]; i++) all3 = all3 " " items[3, i]
      if (!index(all3, "`codex`")) { print "NG: list 3 has no `codex` inline code"; bad = 1 }
      if (!index(all3, "`agy`")) { print "NG: list 3 has no `agy` inline code"; bad = 1 }
    }
    if (!index(outside, "Japanese")) { print "NG: no Japanese word outside code blocks"; bad = 1 }
    exit bad
  }
' "${d}/section.md"
rc=$?

if ! grep -qF 'docs/daihon/' "${d}/section.md"; then
  echo "NG: section does not mention docs/daihon/"
  rc=1
fi

if [ "${rc}" -ne 0 ]; then
  echo "落ちた: README.md の ## Project status の節が期待に合いません" >&2
  exit 1
fi
echo "通った: README.md の ## Project status の節は期待どおり"
exit 0
