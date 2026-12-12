#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s2-c3
# def-hash: sha256:2589fdb09ac3c19cd3805a7f71c0ccb902aba92422577b4745efe7c2551faa0d
# 3 つの差分（Daihon bed8a4a・Kantoku 72cceec・Sakka b23339f からいまの作業ツリーまで）のうち、
# テストのコードの行だけを見て、次を確かめる:
#  - 比べる元にあった #[test] の関数の名前が全部いまも残っている
#  - テストのコードで消えた・書き換わった行は、日付の値だけを変えた行だけ（assert を消す・緩めるが無い）
#  - 差分に #[ignore] を足した行が無い
#  - Kantoku の script-start-busy-retry の commit がテストのコードを変えた分は除く
#  - kantoku-prompt-not-arg の Q-e で認めた、偽のエージェントが頼みを読む 8 行（4 ファイル × 2 行。
#    前後の空白を除いて比べ、ファイルごとに 1 回だけ）は、消えた・書き換わったに数えない
set -u

for r in Daihon Kantoku Sakka; do
  if [ ! -d "${r}" ] || ! git -C "${r}" rev-parse --git-dir >/dev/null 2>&1; then
    echo "${r} のサブモジュールが checkout されていない" >&2
    exit 77
  fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
export LC_ALL=C

# --- Rust のファイルを読み、#[test] の関数の名前（N）と、テストのコードの行（T）を出す awk ---
cat > "${d}/cls.awk" <<'AWK'
function hashes(n,   s, k) { s = ""; for (k = 0; k < n; k++) s = s "#"; return s }
FNR == 1 {
  depth = 0; ins = 0; inraw = 0; rawh = 0; incom = 0
  pend = 0; pcfg = 0; ptest = 0; pendstart = 0
  inreg = 0; regdepth = 0; regopened = 0; regsemi = 0
}
{
  line = $0
  clean = (!ins && !inraw && !incom)
  startreg = 0
  if (clean) {
    t = line; sub(/^[ \t]+/, "", t)
    if (t ~ /^#\[cfg\(test\)\]/) { if (!pend) pendstart = FNR; pend = 1; pcfg = 1 }
    else if (t ~ /^#\[test\]/) { if (!pend) pendstart = FNR; pend = 1; ptest = 1 }
    else if (t ~ /^#!?\[/ || t ~ /^\/\// || t == "") { }
    else if (pend) {
      if (ptest && match(t, /fn[ \t]+[A-Za-z_][A-Za-z0-9_]*/)) {
        nm = substr(t, RSTART, RLENGTH); sub(/^fn[ \t]+/, "", nm)
        print "N\t" FILENAME "\t" nm
      }
      if (!inreg && ((pcfg && t ~ /(^|[ \t])mod[ \t]/) || (ptest && t ~ /(^|[ \t])fn[ \t]/))) {
        inreg = 1; regdepth = depth; regopened = 0; regsemi = 0; startreg = 1
        for (k = pendstart; k < FNR; k++) print "T\t" FILENAME "\t" k
      }
      pend = 0; pcfg = 0; ptest = 0
    }
  }
  n = length(line); i = 1
  while (i <= n) {
    c = substr(line, i, 1)
    if (incom) {
      if (c == "*" && substr(line, i + 1, 1) == "/") { incom--; i += 2; continue }
      if (c == "/" && substr(line, i + 1, 1) == "*") { incom++; i += 2; continue }
      i++; continue
    }
    if (ins) {
      if (c == "\\") { i += 2; continue }
      if (c == "\"") ins = 0
      i++; continue
    }
    if (inraw) {
      if (c == "\"" && substr(line, i + 1, rawh) == hashes(rawh)) { inraw = 0; i += 1 + rawh; continue }
      i++; continue
    }
    if (c == "/" && substr(line, i + 1, 1) == "/") break
    if (c == "/" && substr(line, i + 1, 1) == "*") { incom = 1; i += 2; continue }
    if (c == "r" && match(substr(line, i), /^r#*"/)) {
      p = (i > 1) ? substr(line, i - 1, 1) : ""
      pp = (i > 2) ? substr(line, i - 2, 1) : ""
      if (p !~ /[A-Za-z0-9_]/ || (p == "b" && pp !~ /[A-Za-z0-9_]/)) {
        rawh = RLENGTH - 2; inraw = 1; i += RLENGTH; continue
      }
    }
    if (c == "\"") { ins = 1; i++; continue }
    if (c == "'") {
      if (substr(line, i + 1, 1) == "\\") {
        j = index(substr(line, i + 3), "'")
        if (j > 0) { i = i + 3 + j; continue }
        i++; continue
      }
      if (substr(line, i + 2, 1) == "'") { i += 3; continue }
      i++; continue
    }
    if (c == "{") { depth++; if (inreg && depth > regdepth) regopened = 1 }
    else if (c == "}") depth--
    else if (c == ";" && inreg && !regopened && depth == regdepth) regsemi = 1
    i++
  }
  if (inreg) {
    print "T\t" FILENAME "\t" FNR
    if ((regopened && depth <= regdepth) || (!regopened && regsemi)) inreg = 0
  }
}
AWK

# --- 差分を読み、テストのコードで消えた行と、足された #[ignore] を調べる awk ---
cat > "${d}/diff.awk" <<'AWK'
function norm(s) {
  gsub(/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/, "<DATE>", s)
  gsub(/from_ymd_opt\([ ]*[0-9]+[ ]*,[ ]*[0-9]+[ ]*,[ ]*[0-9]+[ ]*\)/, "from_ymd_opt(<DATE>)", s)
  return s
}
function istest(f, ln) {
  if (f ~ /(^|\/)tests\/.*\.rs$/) return 1
  return ((f SUBSEP ln) in T)
}
function flush(   a, b, ok, s) {
  for (a = 0; a < nd; a++) {
    if (!istest(file, dno[a])) continue
    s = del[a]
    if (s ~ /^[ \t]*$/) continue
    if (("-" SUBSEP file SUBSEP s) in EX) continue
    ok = 0
    for (b = 0; b < na; b++) {
      if (used[b]) continue
      if (add[b] == s || (norm(s) != s && norm(add[b]) == norm(s))) { used[b] = 1; ok = 1; break }
    }
    if (!ok) {
      q = s; sub(/^[ \t]+/, "", q); sub(/[ \t]+$/, "", q)
      if (((file SUBSEP q) in QE) && !((file SUBSEP q) in QU)) { QU[file SUBSEP q] = 1; continue }
      kind =(s ~ /assert/) ? "ASSERT" : "LINE"
      print "BAD\t" kind "\t" REPO "/" file ":" dno[a] "\t" s
    }
  }
  nd = 0; na = 0; split("", used)
}
FILENAME == FLAGS { split($0, x, "\t"); T[x[1] SUBSEP x[2]] = 1; next }
FILENAME == EXCL { split($0, x, "\t"); EX[x[1] SUBSEP x[2] SUBSEP substr($0, length(x[1]) + length(x[2]) + 3)] = 1; next }
FILENAME == QEF { split($0, x, "\t"); QE[x[1] SUBSEP substr($0, length(x[1]) + 2)] = 1; next }
/^diff --git / { flush(); inh = 0; file = ""; oldf = ""; next }
!inh && /^--- / { oldf = substr($0, 5); sub(/^a\//, "", oldf); next }
!inh && /^\+\+\+ / { newf = substr($0, 5); sub(/^b\//, "", newf); file = (oldf == "/dev/null") ? newf : oldf; addfile = newf; next }
/^@@ / {
  flush(); inh = 1
  h = $0; sub(/^@@ -/, "", h); sub(/[ ,].*/, "", h); oline = h + 0
  next
}
inh && /^-/ { s = substr($0, 2); del[nd] = s; dno[nd] = oline; nd++; oline++; next }
inh && /^\+/ {
  s = substr($0, 2); add[na] = s; na++
  if (s ~ /#\[ignore/ && !(("+" SUBSEP addfile SUBSEP s) in EX)) print "IGN\t" REPO "/" addfile "\t" s
  next
}
END { flush() }
AWK

# kantoku-prompt-not-arg の Q-e で認めた 8 行（ファイル<TAB>前後の空白を除いた消えた行）
: > "${d}/none.tsv"
cat > "${d}/qe.tsv" <<'QE'
crates/kantoku-core/tests/common/e2e.rs	for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/common/e2e.rs	prompt="${{last#--print=}}"
crates/kantoku-core/tests/parallel_parts.rs	for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/parallel_parts.rs	prompt="${{last#--print=}}"
crates/kantoku-core/tests/clarify_and_notify.rs	for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/clarify_and_notify.rs	prompt="${{last#--print=}}"
crates/kantoku-core/tests/phase1_capabilities.rs	let worker_script = r##"for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/phase1_capabilities.rs	prompt="${last#--print=}"
QE

# テストの名前を、1 つの版（rev が空なら作業ツリー）について書き出す
names_at() { # repo rev out paths...
  local repo="$1" rev="$2" out="$3"; shift 3
  local w
  if [ -n "${rev}" ]; then
    w="${d}/tree-${repo}-${rev}"
    mkdir -p "${w}"
    git -C "${repo}" archive "${rev}" -- "$@" | (cd "${w}" && tar xf -) || return 1
    (cd "${w}" && find . -name '*.rs' -type f | sed 's|^\./||' > "${d}/list.txt")
  else
    w="${repo}"
    (cd "${w}" && git ls-files -- "$@" | grep '\.rs$' | while IFS= read -r f; do [ -f "${f}" ] && printf '%s\n' "${f}"; done > "${d}/list.txt")
  fi
  : > "${out}.all"
  if [ -s "${d}/list.txt" ]; then
    (cd "${w}" && tr '\n' '\0' < "${d}/list.txt" | xargs -0 awk -f "${d}/cls.awk") > "${out}.all" || return 1
  fi
  awk -F '\t' '$1 == "N" { print $3 }' "${out}.all" | sort -u > "${out}"
  awk -F '\t' '$1 == "T" { print $2 "\t" $3 }' "${out}.all" > "${out}.flags"
}

fail=0
ng() { echo "NG: $*"; fail=1; }

check_repo() { # repo base excl-commit paths...
  local repo="$1" base="$2" br="$3"; shift 3
  if ! git -C "${repo}" cat-file -e "${base}^{commit}" 2>/dev/null; then
    ng "${repo} に比べる元の commit ${base} が無い"; return
  fi
  : > "${d}/${repo}.excl"
  : > "${d}/${repo}.exnames"
  if [ -n "${br}" ]; then
    # script-start-busy-retry の commit が足した・消した行（ファイルごと）と、消したテストの名前を除く
    git -C "${repo}" diff -U0 --no-color --no-renames --no-ext-diff "${br}^" "${br}" -- "$@" | awk '
      /^diff --git / { inh = 0; next }
      !inh && /^--- / { o = substr($0, 5); sub(/^a\//, "", o); next }
      !inh && /^\+\+\+ / { nw = substr($0, 5); sub(/^b\//, "", nw); next }
      /^@@ / { inh = 1; next }
      inh && /^-/ { print "-\t" o "\t" substr($0, 2); next }
      inh && /^\+/ { print "+\t" nw "\t" substr($0, 2); next }' > "${d}/${repo}.excl"
    names_at "${repo}" "$(git -C "${repo}" rev-parse --short "${br}^")" "${d}/${repo}.brp" "$@" || { ng "${repo} の ${br}^ を読めない"; return; }
    names_at "${repo}" "$(git -C "${repo}" rev-parse --short "${br}")" "${d}/${repo}.br" "$@" || { ng "${repo} の ${br} を読めない"; return; }
    comm -23 "${d}/${repo}.brp" "${d}/${repo}.br" > "${d}/${repo}.exnames"
  fi

  names_at "${repo}" "${base}" "${d}/${repo}.base" "$@" || { ng "${repo} の ${base} を読めない"; return; }
  names_at "${repo}" "" "${d}/${repo}.now" "$@" || { ng "${repo} の作業ツリーを読めない"; return; }
  if [ ! -s "${d}/${repo}.base" ]; then
    ng "${repo} の ${base} に #[test] の関数が 1 つも見つからない（読み方がおかしい）"; return
  fi

  local missing
  missing="$(comm -23 "${d}/${repo}.base" "${d}/${repo}.now" | comm -23 - "${d}/${repo}.exnames")"
  if [ -n "${missing}" ]; then
    ng "${repo} で、${base} にあったテストが消えた: $(printf '%s' "${missing}" | tr '\n' ' ')"
  fi

  git -C "${repo}" diff -U0 --no-color --no-renames --no-ext-diff "${base}" -- "$@" > "${d}/${repo}.diff" || { ng "${repo} の差分を取れない"; return; }
  local qef="${d}/none.tsv"
  [ "${repo}" = Kantoku ] && qef="${d}/qe.tsv"
  awk -v REPO="${repo}" -v FLAGS="${d}/${repo}.base.flags" -v EXCL="${d}/${repo}.excl" -v QEF="${qef}" \
    -f "${d}/diff.awk" "${d}/${repo}.base.flags" "${d}/${repo}.excl" "${qef}" "${d}/${repo}.diff" > "${d}/${repo}.res"
  local kind where text
  while IFS="$(printf '\t')" read -r tag kind where text; do
    case "${tag}" in
      BAD)
        if [ "${kind}" = ASSERT ]; then
          ng "${where} のテストの assert の行が、日付の値を変えただけではない形で消えた・書き換わった: ${text}"
        else
          ng "${where} のテストのコードの行が、日付の値を変えただけではない形で消えた・書き換わった: ${text}"
        fi ;;
      IGN)
        ng "${kind} に #[ignore] を足した行がある: ${where}" ;;
    esac
  done < "${d}/${repo}.res"
  echo "${repo}: 比べる元のテスト $(wc -l < "${d}/${repo}.base" | tr -d ' ') 個、いま $(wc -l < "${d}/${repo}.now" | tr -d ' ') 個"
}

br="$(git -C Kantoku log --format=%h --grep='^script-start-busy-retry:' 72cceec..HEAD 2>/dev/null | head -n 1)"
if [ -z "${br}" ]; then
  echo "Kantoku に script-start-busy-retry の commit が見つからないので、除く分は無しで確かめる"
fi

check_repo Daihon bed8a4a "" crates
check_repo Kantoku 72cceec "${br}" crates
check_repo Sakka b23339f "" src tests

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 前からあるテストは全部残り、テストのコードの消えた・書き換わった行は日付の値の変更だけ、#[ignore] の追加も無い"
exit 0
