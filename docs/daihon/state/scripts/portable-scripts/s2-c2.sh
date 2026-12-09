#!/usr/bin/env bash
# daihon-check: portable-scripts/s2-c2
# def-hash: sha256:8468930dfd4aaea85780d2d2f0e04d8ab94cc81f3085a2d9a5ceb38c9314f458
# docs/daihon/state/scripts を macOS にしかない道具の名前で grep -rlE し、出たスクリプト
# （portable-scripts と own-scripts-no-mac-tools のものは除く）を 1 つずつ読む。
# 道具を実際に打つ行（コメントの中だけ・文字列の中だけ・別の OS の書き方へ落ちる形は除く）が
# あるスクリプトは、その行より前に「OS を確かめ、macOS でないときに理由を標準エラーに出して
# exit 77 する」行を持っていることを確かめる。
# カレントディレクトリはリポジトリのルート。何も書き換えない。
set -uo pipefail

PAT='osascript|pbcopy|pbpaste|sw_vers|plutil|launchctl|mdfind|ditto|date -j|stat -f'
DIR="docs/daihon/state/scripts"

if [ ! -d "${DIR}" ]; then
  echo "NG: ${DIR} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

grep -rlE "${PAT}" "${DIR}" >"${d}/hits"
code=$?
if [ "${code}" -gt 1 ]; then
  echo "NG: grep が終了コード ${code} で失敗した"
  exit 1
fi

ng=0
checked=0
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  case "${f}" in
    "${DIR}/portable-scripts/"*|"${DIR}/own-scripts-no-mac-tools/"*) continue ;;
  esac
  checked=$((checked + 1))
  res="$(awk '
    function isword(c) { return (c ~ /[A-Za-z0-9_-]/) }
    # s の中に語 w が（前後が語の文字でない形で）あれば 1
    function hasword(s, w,   i, p, rest, b, a) {
      rest = s; p = 0
      while ((i = index(rest, w)) > 0) {
        b = (p + i > 1) ? substr(s, p + i - 1, 1) : ""
        a = substr(s, p + i + length(w), 1)
        if ((b == "" || !isword(b)) && (a == "" || !isword(a))) return 1
        p = p + i; rest = substr(s, p + 1)
      }
      return 0
    }
    { raw[NR] = $0 }
    END {
      n = NR
      # 1) 引用の状態を行をまたいで追い、各行の「コードとして読まれる部分」code[] と
      #    「引用の中の部分」str[] を作る。コメントは切り落とす。ヒアドキュメントの本文は文字列扱い。
      top = 1; st[1] = "N"; hd = ""
      for (ln = 1; ln <= n; ln++) {
        line = raw[ln]; c1 = ""; s1 = ""
        if (hd != "") {
          t = line; sub(/^[\t]+/, "", t)
          if (t == hd) hd = ""
          code[ln] = ""; str[ln] = line; continue
        }
        L = length(line)
        for (i = 1; i <= L; i++) {
          ch = substr(line, i, 1); s = st[top]
          if (s == "N") {
            if (ch == "\\") { c1 = c1 ch substr(line, i + 1, 1); i++; continue }
            if (ch == "#" && (i == 1 || substr(line, i - 1, 1) ~ /[ \t;]/)) break
            if (ch == "'\''") { st[++top] = "S"; c1 = c1 " "; continue }
            if (ch == "\"") { st[++top] = "D"; c1 = c1 " "; continue }
            if (ch == "(") { st[++top] = "N"; c1 = c1 ch; continue }
            if (ch == ")" && top > 1) { top--; c1 = c1 ch; continue }
            if (ch == "<" && substr(line, i, 2) == "<<" && substr(line, i, 3) != "<<<") {
              rest = substr(line, i + 2); sub(/^-/, "", rest); sub(/^[ \t]*/, "", rest)
              if (match(rest, /^['\''"]?[A-Za-z_][A-Za-z0-9_]*/)) {
                w = substr(rest, RSTART, RLENGTH); gsub(/['\''"]/, "", w); hd = w
              }
            }
            c1 = c1 ch
          } else if (s == "S") {
            if (ch == "'\''") { top--; c1 = c1 " "; continue }
            s1 = s1 ch; c1 = c1 " "
          } else {
            if (ch == "\\") { s1 = s1 ch substr(line, i + 1, 1); c1 = c1 "  "; i++; continue }
            if (ch == "\"") { top--; c1 = c1 " "; continue }
            if (ch == "$" && substr(line, i + 1, 1) == "(") { st[++top] = "N"; c1 = c1 "$("; i++; continue }
            s1 = s1 ch; c1 = c1 " "
          }
        }
        code[ln] = c1; str[ln] = s1
      }
      # 2) 「理由を標準エラーに出して exit 77 する」関数の名前を集める
      nf = 0
      for (ln = 1; ln <= n; ln++) {
        if (match(code[ln], /^[ \t]*(function[ \t]+)?[A-Za-z_][A-Za-z0-9_]*[ \t]*\(\)/)) {
          nm = substr(code[ln], RSTART, RLENGTH); sub(/^[ \t]*(function[ \t]+)?/, "", nm); sub(/[ \t]*\(\)$/, "", nm)
          body = ""
          for (k = ln; k <= n && k < ln + 15; k++) { body = body " " code[k]; if (code[k] ~ /}[ \t;]*$/) break }
          if (body ~ /exit[ \t]+77/ && body ~ /(1?>&2|>[ \t]*\/dev\/stderr)/) fn[++nf] = nm
        }
      }
      ntools = split("osascript pbcopy pbpaste sw_vers plutil launchctl mdfind ditto", tools, " ")
      # 3) 道具を実際に打つ行を探し、その前に OS の門があるか見る
      for (ln = 1; ln <= n; ln++) {
        used = ""
        for (t = 1; t <= ntools; t++) {
          if (hasword(code[ln], tools[t])) { used = tools[t]; break }
          if (hasword(str[ln], tools[t]) && code[ln] ~ /(^|[^A-Za-z0-9_])(bash|sh|zsh)[ \t]+-c|(^|[^A-Za-z0-9_])eval([ \t]|$)/) { used = tools[t]; break }
        }
        if (used == "") {
          if (code[ln] ~ /(^|[^A-Za-z0-9_-])date[ \t]+(-[A-Za-z]+[ \t]+)*-j/) used = "date -j"
          else if (code[ln] ~ /(^|[^A-Za-z0-9_-])stat[ \t]+(-[A-Za-z]+[ \t]+)*-f/) used = "stat -f"
          if (used != "") {
            # 別の OS の書き方へ落ちる形（前後 3 行に date -d / stat -c などがある）は除く
            alt = (used == "date -j") ? "(^|[^A-Za-z0-9_-])(date[ \t]+(-[A-Za-z]+[ \t]+)*-d|gdate)" : "(^|[^A-Za-z0-9_-])(stat[ \t]+(-[A-Za-z]+[ \t]+)*-c|gstat)"
            for (k = ln - 3; k <= ln + 3; k++) if (k >= 1 && k <= n && code[k] ~ alt) { used = ""; break }
          }
        }
        if (used == "") continue
        ok = 0
        for (g = 1; g < ln && !ok; g++) {
          if (!(code[g] ~ /(uname|OSTYPE)/ && raw[g] ~ /[Dd]arwin/)) continue
          win = ""
          for (k = g; k < ln && k <= g + 6; k++) win = win " " code[k] " " str[k]
          neg = (win ~ /(!|\|\||else|\*\))/)
          e77 = (win ~ /exit[ \t]+77/ && win ~ /(1?>&2|>[ \t]*\/dev\/stderr)/)
          if (!e77) for (q = 1; q <= nf; q++) if (hasword(win, fn[q])) { e77 = 1; break }
          if (neg && e77) ok = 1
        }
        if (!ok) { printf "%d\t%s\n", ln, used; exit }
      }
    }
  ' "${f}")"
  if [ -n "${res}" ]; then
    ln="${res%%	*}"
    tool="${res#*	}"
    echo "NG: ${f} の ${ln} 行目で ${tool} を打つが、その前に macOS でないとき理由を標準エラーに出して exit 77 する OS の確かめが無い"
    ng=1
  else
    echo "ok: ${f}（実際に打つ行が無いか、その前に OS の確かめがある）"
  fi
done <"${d}/hits"

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "確かめたスクリプト: ${checked} 本。どれも条件を満たす"
exit 0
