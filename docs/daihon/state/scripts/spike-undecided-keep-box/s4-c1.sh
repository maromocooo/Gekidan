#!/usr/bin/env bash
# daihon-check: spike-undecided-keep-box/s4-c1
# def-hash: sha256:8e21d044bcb22a86afcc8daf8d66688148796728e4d94587a905d7d8820aa048
# 前からあるテストの行が残っている:
# `git -C Kantoku diff --no-renames ee302b1 -- crates`（作業中のフォルダの変更も含む）の消えた行のうち、
# ee302b1 のファイルでテストのコード（tests/ の下の .rs、#[cfg(test)] の mod の中、#[test] の関数の中）
# に当たる行が 0 行であること。ただし、オーナーが kantoku-prompt-not-arg の Q-e で認めた、
# 偽のエージェントが頼みを読む 8 行の書き換え（決めたファイルの決めた行を、そのファイルで 1 回ずつ）は数えない。
set -u

base=ee302b1

if ! command -v git >/dev/null 2>&1; then
  echo "git がありません" >&2
  exit 77
fi
if [ ! -e Kantoku/.git ]; then
  echo "Kantoku のサブモジュールがありません" >&2
  exit 77
fi
if ! git -C Kantoku rev-parse --verify --quiet "${base}^{commit}" >/dev/null; then
  echo "Kantoku に ${base} がありません" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! git -C Kantoku diff --no-color --no-ext-diff --no-renames -U0 "${base}" -- crates > "${d}/diff.txt"; then
  echo "NG: git -C Kantoku diff --no-renames ${base} -- crates が失敗しました"
  exit 1
fi

# 消えた行を「パス<TAB>ee302b1 での行番号<TAB>中身」で並べる。
awk '
  /^diff --git / { path = ""; next }
  /^--- / {
    p = substr($0, 5)
    if (p == "/dev/null") { path = "" } else { sub(/^a\//, "", p); path = p }
    next
  }
  /^\+\+\+ / { next }
  /^@@ / {
    h = $2; sub(/^-/, "", h); split(h, a, ","); ln = a[1] + 0
    next
  }
  /^-/ {
    if (path != "") { printf "%s\t%d\t%s\n", path, ln, substr($0, 2) }
    ln++
    next
  }
' "${d}/diff.txt" > "${d}/removed.txt"

# ee302b1 の .rs のファイルで、テストのコードに当たる行の番号を出す
# （波かっこを数えて範囲を決める。文字列・文字・コメントの中の波かっこは数えない）。
# 出力: 行番号 1 行ずつ。#[cfg(test)] の付いた外置きの mod（`mod x;`）は "OUTLINE <名前>" で出す。
cat > "${d}/ranges.awk" <<'AWK'
function strip(s,    out, i, n, c, c2, j, k, hashes) {
  out = ""; n = length(s); i = 1
  while (i <= n) {
    c = substr(s, i, 1); c2 = substr(s, i, 2)
    if (st == "block") {
      if (c2 == "*/") { st = ""; i += 2; continue }
      i++; continue
    }
    if (st == "str") {
      if (c == "\\") { i += 2; continue }
      if (c == "\"") { st = ""; out = out "\"\""; i++; continue }
      i++; continue
    }
    if (st == "raw") {
      if (c == "\"" && substr(s, i + 1, rawn) == rawh) { st = ""; out = out "\"\""; i += 1 + rawn; continue }
      i++; continue
    }
    if (c2 == "//") { break }
    if (c2 == "/*") { st = "block"; i += 2; continue }
    if (c == "\"") { st = "str"; i++; continue }
    if ((c == "r" || c2 == "br") && (i == 1 || substr(s, i - 1, 1) !~ /[A-Za-z0-9_]/)) {
      j = i + (c == "r" ? 1 : 2); hashes = ""
      while (substr(s, j, 1) == "#") { hashes = hashes "#"; j++ }
      if (substr(s, j, 1) == "\"") { st = "raw"; rawh = hashes; rawn = length(hashes); i = j + 1; continue }
    }
    if (c == "'") {
      if (substr(s, i + 1, 1) == "\\") {
        k = index(substr(s, i + 2), "'")
        if (k > 0) { out = out "' '"; i = i + 2 + k; continue }
      } else if (substr(s, i + 2, 1) == "'") { out = out "' '"; i += 3; continue }
      out = out c; i++; continue
    }
    out = out c; i++
  }
  return out
}
# 先頭の属性 `#[...]`（`#![...]`）を角かっこを数えて取り除く。閉じないとき（次の行へ続く属性）は残りを全部捨てる。
function drop_attr(s,    i, n, c, lv) {
  n = length(s); lv = 0
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "[") lv++
    else if (c == "]") { lv--; if (lv == 0) return substr(s, i + 1) }
  }
  return ""
}
BEGIN { st = ""; depth = 0; inreg = 0; pend = ""; pstart = 0 }
{
  t = strip($0)
  if (!inreg) {
    rest = t
    while (1) {
      gsub(/^[ \t]+/, "", rest)
      if (rest ~ /^#\[cfg\(test\)\]/) { if (pend == "") pstart = NR; pend = "cfg"; rest = drop_attr(rest); continue }
      if (rest ~ /^#\[test\]/ || rest ~ /^#\[[A-Za-z_:]*::test[]( ]/) { if (pend == "") pstart = NR; if (pend != "cfg") pend = "test"; rest = drop_attr(rest); continue }
      if (rest ~ /^#!?\[/) { rest = drop_attr(rest); continue }
      break
    }
    if (pend != "" && rest != "") {
      if (pend == "cfg" && rest ~ /^(pub(\([^)]*\))?[ \t]+)?mod[ \t]+[A-Za-z_][A-Za-z0-9_]*/) {
        m = rest; sub(/^(pub(\([^)]*\))?[ \t]+)?mod[ \t]+/, "", m)
        name = m; sub(/[^A-Za-z0-9_].*$/, "", name)
        after = substr(m, length(name) + 1); gsub(/^[ \t]+/, "", after)
        if (substr(after, 1, 1) == ";") {
          print "OUTLINE " name
          pend = ""
        } else {
          inreg = 1; opened = 0; d0 = depth; rstart = pstart; pend = ""
        }
      } else if (rest ~ /(^|[ \t])fn[ \t]/ && (pend == "test" || pend == "cfg")) {
        inreg = 1; opened = 0; d0 = depth; rstart = pstart; pend = ""
      } else if (pend == "cfg" && rest !~ /(^|[ \t])(mod|fn)([ \t]|$)/) {
        pend = ""
      } else if (pend == "test" && rest !~ /(^|[ \t])fn([ \t]|$)/) {
        pend = ""
      }
    }
    if (inreg) { for (x = rstart; x < NR; x++) print x }
  }
  closed = 0
  n = length(t)
  for (i = 1; i <= n; i++) {
    c = substr(t, i, 1)
    if (c == "{") { depth++; if (inreg && !opened && depth == d0 + 1) opened = 1 }
    else if (c == "}") { depth--; if (inreg && opened && depth == d0) closed = 1 }
  }
  if (inreg) { print NR; if (closed) inreg = 0 }
}
AWK

# あるファイルが、親のファイルで #[cfg(test)] の外置きの mod として読み込まれているか。
is_outline_test_mod() {
  f="$1"
  dir="${f%/*}"; base_name="${f##*/}"
  if [ "${base_name}" = "mod.rs" ]; then
    name="${dir##*/}"; pdir="${dir%/*}"
    parents="${pdir}/mod.rs ${pdir}/lib.rs ${pdir}/main.rs ${pdir}.rs"
  else
    name="${base_name%.rs}"
    parents="${dir}/mod.rs ${dir}/lib.rs ${dir}/main.rs ${dir}.rs"
  fi
  for p in ${parents}; do
    if git -C Kantoku cat-file -e "${base}:${p}" 2>/dev/null; then
      git -C Kantoku show "${base}:${p}" | awk -f "${d}/ranges.awk" | grep -qx "OUTLINE ${name}" && return 0
    fi
  done
  return 1
}

: > "${d}/hits.txt"
cut -f1 "${d}/removed.txt" | sort -u > "${d}/files.txt"
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  case "${f}" in
    *.rs) ;;
    *) continue ;;
  esac
  awk -F '\t' -v f="${f}" '$1 == f' "${d}/removed.txt" > "${d}/rm-one.txt"
  case "/${f}" in
    */tests/*)
      cat "${d}/rm-one.txt" >> "${d}/hits.txt"
      continue
      ;;
  esac
  if is_outline_test_mod "${f}"; then
    cat "${d}/rm-one.txt" >> "${d}/hits.txt"
    continue
  fi
  if ! git -C Kantoku show "${base}:${f}" > "${d}/old.rs" 2>/dev/null; then
    echo "NG: ${base} の ${f} を読めません"
    exit 1
  fi
  awk -f "${d}/ranges.awk" "${d}/old.rs" | grep -v '^OUTLINE ' | sort -u > "${d}/testlines.txt"
  awk -F '\t' 'NR == FNR { t[$1] = 1; next } ($2 in t)' "${d}/testlines.txt" "${d}/rm-one.txt" >> "${d}/hits.txt"
done < "${d}/files.txt"


# オーナーが認めた 8 行（パス|前後の空白を除いた中身）。どれも、そのファイルで 1 回だけ数えない。
cat > "${d}/allowed.txt" <<'ALLOW'
crates/kantoku-core/tests/common/e2e.rs|for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/common/e2e.rs|prompt="${{last#--print=}}"
crates/kantoku-core/tests/parallel_parts.rs|for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/parallel_parts.rs|prompt="${{last#--print=}}"
crates/kantoku-core/tests/clarify_and_notify.rs|for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/clarify_and_notify.rs|prompt="${{last#--print=}}"
crates/kantoku-core/tests/phase1_capabilities.rs|let worker_script = r##"for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/phase1_capabilities.rs|prompt="${last#--print=}"
ALLOW

awk -F '\t' '
  NR == FNR {
    k = index($0, "|")
    key = substr($0, 1, k - 1) SUBSEP substr($0, k + 1)
    allow[key]++
    next
  }
  {
    s = $3; gsub(/^[ \t]+/, "", s); gsub(/[ \t\r]+$/, "", s)
    key = $1 SUBSEP s
    if ((key in allow) && allow[key] > 0) { allow[key]--; next }
    print
  }
' "${d}/allowed.txt" "${d}/hits.txt" > "${d}/counted.txt"

count="$(wc -l < "${d}/counted.txt" | tr -d ' ')"
if [ "${count}" != "0" ]; then
  first="$(head -n 1 "${d}/counted.txt" | awk -F '\t' '{ s = $3; gsub(/^[ \t]+/, "", s); printf "%s:%s %s", $1, $2, s }')"
  echo "NG: 前からあるテストのコードで消えた・書き換えた行が ${count} 行あります（認められた 8 行を除く。最初: ${first}）"
  awk -F '\t' '{ printf "  %s:%s: %s\n", $1, $2, $3 }' "${d}/counted.txt" >&2
  exit 1
fi
echo "テストのコードで消えた行: 0 行（認められた書き換えを除く）"
exit 0
