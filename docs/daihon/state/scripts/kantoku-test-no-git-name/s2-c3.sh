#!/usr/bin/env bash
# daihon-check: kantoku-test-no-git-name/s2-c3
# def-hash: sha256:1a6dcce420032f48d3834caf9a804f69398b30e478bbf73d7861c6cb18cfaafe
# 0701893 からの Kantoku/crates の差分で、テストの名前が全部残り、テストの中の assert の消し・
# 期待の緩めが無いことを確かめる。許すのは agent_runs_cli.rs の日付だけの書き換え 2 つ（各 1 回）と、
# kantoku-prompt-not-arg の Q-e で認められた、偽のエージェントが頼みを読む 8 行（各ファイルで各 1 回）。
set -u

base=0701893

if ! git -C Kantoku cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "Kantoku に ${base} の commit が無く、この環境では比べられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

# ---- 差分を読む ----
if ! git -C Kantoku diff --no-color --no-ext-diff "${base}" -- crates > "${d}/diff"; then
  echo "NG: git -C Kantoku diff ${base} -- crates が失敗した"
  exit 1
fi

# ---- awk の道具 ----
# #[test] の付いた関数の名前を出す
cat > "${d}/names.awk" <<'AWK'
/^[[:space:]]*#\[test\]/ { f = 1; next }
f && match($0, /(^|[^A-Za-z0-9_])fn[[:space:]]+[A-Za-z0-9_]+/) {
  s = substr($0, RSTART, RLENGTH)
  sub(/^.*fn[[:space:]]+/, "", s)
  print s
  f = 0
}
AWK

# 古いファイルで「テストのコード」の行番号を出す。tests/ の下はファイル全体、
# ソースは #[cfg(test)] の付いた項目（rustfmt の字下げで、同じ字下げの } まで）。
cat > "${d}/testlines.awk" <<'AWK'
{
  if (WHOLE == 1) { print FNR; next }
  if (!inr) {
    if ($0 ~ /^[[:space:]]*#\[cfg\((all\()?test[,)]/) { pend = 1; print FNR; next }
    if (pend) {
      if ($0 ~ /^[[:space:]]*#\[/ || $0 ~ /^[[:space:]]*$/ || $0 ~ /^[[:space:]]*\/\//) { print FNR; next }
      pend = 0
      print FNR
      if ($0 ~ /;[[:space:]]*$/ && $0 !~ /\{/) { next }
      match($0, /^[[:space:]]*/)
      ind = substr($0, 1, RLENGTH)
      if ($0 ~ /\{[[:space:]]*\}[[:space:]]*$/) { next }
      inr = 1
      next
    }
    next
  }
  print FNR
  if (substr($0, 1, length(ind) + 1) == ind "}") { inr = 0 }
}
AWK

# 古いファイルで assert マクロ（assert! / assert_eq! / assert_ne! / debug_assert! など）の呼び出しにかかる行番号を出す
cat > "${d}/ranges.awk" <<'AWK'
function strip(s) {
  gsub(/\\\\/, "", s)
  gsub(/\\"/, "", s)
  gsub(/"[^"]*"/, "\"\"", s)
  gsub(/'.'/, "", s)
  sub(/\/\/.*/, "", s)
  return s
}
{
  s = strip($0)
  if (!inr && s ~ /(^|[^A-Za-z0-9_])(debug_)?assert[a-z_]*!/) { inr = 1; bal = 0; opened = 0; n = 0 }
  if (inr) {
    print FNR
    t = s
    o = gsub(/[(\[{]/, "", t)
    t = s
    c = gsub(/[)\]}]/, "", t)
    bal += o - c
    if (o > 0) opened = 1
    n++
    if ((opened && bal <= 0) || n > 80) inr = 0
  }
}
AWK

# 差分を読み、テストのコードで消えた・書き換わった行のうち、
#  - assert の呼び出しにかかる行（同じファイルの足した側に全く同じ行があるもの＝移しただけ、は除く）
#  - 書いてある値（文字列・数・true/false）が、同じファイルの足した側のどの 1 行にも揃って残っていない行
# と、足した should_panic / ignore を出す。許された日付の書き換え 2 つは 1 回ずつ数えない。
cat > "${d}/scan.awk" <<'AWK'
function trim(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
function lits(s, out,   n, t, m) {
  n = 0
  t = s
  gsub(/\\\\/, "\001", t)
  gsub(/\\"/, "\002", t)
  sub(/^[[:space:]]*\/\/.*/, "", t)
  while (match(t, /"[^"]*"/)) {
    out[++n] = substr(t, RSTART, RLENGTH)
    t = substr(t, 1, RSTART - 1) " " substr(t, RSTART + RLENGTH)
  }
  sub(/\/\/.*/, "", t)
  while (match(t, /(^|[^A-Za-z0-9_])([0-9][0-9_.]*|true|false)([^A-Za-z0-9_]|$)/)) {
    m = substr(t, RSTART, RLENGTH)
    gsub(/^[^A-Za-z0-9_]|[^A-Za-z0-9_]$/, "", m)
    out[++n] = m
    t = substr(t, RSTART + RLENGTH)
  }
  return n
}
BEGIN {
  while ((getline l < RANGES) > 0) { ahit[l] = 1 }
  while ((getline l < TESTS) > 0) { thit[l] = 1 }
  af = "crates/kantoku-cli/tests/agent_runs_cli.rs"
  a_old = "assert!(p.contains(\"2026-12-09\"), \"{p}\");"
  a_new = "assert!(p.contains(\"2099-12-31\"), \"{p}\");"
  b_old = "let text = std::fs::read_to_string(&path).unwrap().replace(\"deadline: 2026-12-09\", \"deadline: 2020-01-01\");"
  b_new = "let text = std::fs::read_to_string(&path).unwrap().replace(\"deadline: 2099-12-31\", \"deadline: 2020-01-01\");"
  # 偽のエージェントが頼みを読む行（前後の空白を除いて比べる）。各ファイルで各 1 回だけ数えない。
  e_for = "for a in \"$@\"; do last=\"$a\"; done"
  e_pr2 = "prompt=\"${{last#--print=}}\""
  ex["crates/kantoku-core/tests/common/e2e.rs" SUBSEP e_for] = 1
  ex["crates/kantoku-core/tests/common/e2e.rs" SUBSEP e_pr2] = 1
  ex["crates/kantoku-core/tests/parallel_parts.rs" SUBSEP e_for] = 1
  ex["crates/kantoku-core/tests/parallel_parts.rs" SUBSEP e_pr2] = 1
  ex["crates/kantoku-core/tests/clarify_and_notify.rs" SUBSEP e_for] = 1
  ex["crates/kantoku-core/tests/clarify_and_notify.rs" SUBSEP e_pr2] = 1
  ex["crates/kantoku-core/tests/phase1_capabilities.rs" SUBSEP "let worker_script = r##\"" e_for] = 1
  ex["crates/kantoku-core/tests/phase1_capabilities.rs" SUBSEP "prompt=\"${last#--print=}\""] = 1
}
/^diff --git / { file = ""; inh = 0; next }
!inh && /^--- / { p = substr($0, 5); sub(/^a\//, "", p); if (p != "/dev/null") file = p; next }
!inh && /^\+\+\+ / { p = substr($0, 5); sub(/^b\//, "", p); if (file == "" && p != "/dev/null") file = p; next }
/^@@ / {
  inh = 1
  h = $2; sub(/^-/, "", h); split(h, a, ","); old = a[1] + 0
  next
}
!inh { next }
/^\\/ { next }
/^-/ {
  key = file ":" old
  if (key in thit) {
    nd++
    df[nd] = file; dl[nd] = old; dt[nd] = trim(substr($0, 2)); da[nd] = (key in ahit) ? 1 : 0
  }
  old++
  next
}
/^\+/ {
  line = trim(substr($0, 2))
  na++
  af_[na] = file; at_[na] = line
  addcnt[file SUBSEP line]++
  if (line ~ /#\[[[:space:]]*should_panic/) print "ATTR\t" file "\t-\t" line
  if (line ~ /#\[[[:space:]]*ignore/) print "ATTR\t" file "\t-\t" line
  next
}
{ old++ }
END {
  a_ok = (addcnt[af SUBSEP a_new] > 0) ? 1 : 0
  b_ok = (addcnt[af SUBSEP b_new] > 0) ? 1 : 0
  for (i = 1; i <= nd; i++) {
    f = df[i]; t = dt[i]
    if (f == af && t == a_old && a_ok) { a_ok = 0; continue }
    if (f == af && t == b_old && b_ok) { b_ok = 0; continue }
    if (((f SUBSEP t) in ex) && ex[f SUBSEP t] > 0) { ex[f SUBSEP t] = 0; continue }
    if (addcnt[f SUBSEP t] > 0) { addcnt[f SUBSEP t]--; continue }
    if (da[i]) { print "DEL\t" f "\t" dl[i] "\t" t; continue }
    split("", L)
    n = lits(t, L)
    if (n == 0) continue
    kept = 0
    for (j = 1; j <= na && !kept; j++) {
      if (af_[j] != f) continue
      all = 1
      for (k = 1; k <= n; k++) if (index(at_[j], L[k]) == 0) { all = 0; break }
      if (all) kept = 1
    }
    if (!kept) print "VAL\t" f "\t" dl[i] "\t" t
  }
}
AWK

# ---- 1. テストの名前が全部残っている ----
git -C Kantoku ls-tree -r --name-only "${base}" -- crates | grep '\.rs$' > "${d}/oldfiles" || true
if [ ! -s "${d}/oldfiles" ]; then
  echo "NG: ${base} の Kantoku/crates に .rs のファイルが見つからない"
  exit 1
fi

# 今の crates 全体の名前（ファイルが移った場合の受け皿）
: > "${d}/allnow"
find Kantoku/crates -name '*.rs' -type f -not -path '*/target/*' > "${d}/nowfiles"
while IFS= read -r f; do
  awk -f "${d}/names.awk" "${f}" >> "${d}/allnow"
done < "${d}/nowfiles"
sort -u "${d}/allnow" -o "${d}/allnow"

oldcount=0
while IFS= read -r f; do
  git -C Kantoku show "${base}:${f}" 2>/dev/null | awk -f "${d}/names.awk" | sort -u > "${d}/old_names"
  [ -s "${d}/old_names" ] || continue
  oldcount=$((oldcount + $(wc -l < "${d}/old_names")))
  if [ -f "Kantoku/${f}" ]; then
    awk -f "${d}/names.awk" "Kantoku/${f}" | sort -u > "${d}/now_names"
  else
    cp "${d}/allnow" "${d}/now_names"
  fi
  missing="$(comm -23 "${d}/old_names" "${d}/now_names" | tr '\n' ' ')"
  if [ -n "${missing}" ]; then
    echo "NG: ${f} から ${base} にあったテストが消えた: ${missing}"
    fail=1
  fi
done < "${d}/oldfiles"

if [ "${oldcount}" -eq 0 ]; then
  echo "NG: ${base} の Kantoku/crates に #[test] の関数が 1 つも見つからない（読み取りに失敗）"
  exit 1
fi

# ---- 2. テストの中の assert の消し・書き換え、期待を緩める変更が無い ----
grep '^diff --git ' "${d}/diff" | sed -e 's|^diff --git a/||' -e 's| b/.*$||' | grep '\.rs$' | sort -u > "${d}/difffiles" || true
: > "${d}/ranges"
: > "${d}/tests"
while IFS= read -r f; do
  git -C Kantoku cat-file -e "${base}:${f}" 2>/dev/null || continue
  whole=0
  case "${f}" in
    */tests/*) whole=1 ;;
  esac
  git -C Kantoku show "${base}:${f}" > "${d}/oldsrc"
  awk -f "${d}/ranges.awk" "${d}/oldsrc" | sed "s|^|${f}:|" >> "${d}/ranges"
  awk -v WHOLE="${whole}" -f "${d}/testlines.awk" "${d}/oldsrc" | sed "s|^|${f}:|" >> "${d}/tests"
done < "${d}/difffiles"

awk -v RANGES="${d}/ranges" -v TESTS="${d}/tests" -f "${d}/scan.awk" "${d}/diff" > "${d}/found"

if [ -s "${d}/found" ]; then
  while IFS="$(printf '\t')" read -r kind f ln text; do
    case "${kind}" in
      DEL) echo "NG: ${f} の ${ln} 行目の、テストの中の assert の行が消えた・書き換わった: ${text}" ;;
      VAL) echo "NG: ${f} の ${ln} 行目の、テストの中の値が書き換わった・消えた: ${text}" ;;
      *) echo "NG: ${f} に落ちても通るようにする属性が足された: ${text}" ;;
    esac
  done < "${d}/found"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: ${base} のテスト ${oldcount} 本の名前が全部残り、テストの中の assert の消し・期待の緩めは無い（許された日付の書き換え 2 つと偽のエージェントの 8 行のみ）"
exit 0
