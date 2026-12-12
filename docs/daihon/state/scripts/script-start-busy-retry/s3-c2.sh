#!/usr/bin/env bash
# daihon-check: script-start-busy-retry/s3-c2
# def-hash: sha256:2d93e140698990b3ecc65610da03205d7ef5a9187b6d6b8bb69eb515afd8bd30
# 72cceec の Kantoku/crates にあった #[test] の名前が今も全部あり、前からあるテストの中の
# 行（assert など）を消す・書き換える・緩める変更が差分に無いことを確かめる。
# 許されるのは agent_runs_cli.rs の見本の期限の日付だけの書き換え 2 つ（各 1 回）と、
# 偽のエージェントが頼みを読む 8 行（4 ファイル × 2 行、各ファイルで 1 回ずつ）の消し。
set -u

base=72cceec
repo=Kantoku

if ! command -v git >/dev/null 2>&1; then
  echo "git が無いので確かめられない" >&2
  exit 77
fi
if ! git -C "${repo}" cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "Kantoku に ${base} が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

ng=0
fail() {
  echo "NG: $*"
  ng=1
}

# #[test] の付いた関数の名前を出す（標準入力から）
test_names() {
  awk '
    /^[[:space:]]*#\[test\]/ { pending = 1; next }
    pending && /^[[:space:]]*(pub[^ ]* )?(async )?fn[[:space:]]+[A-Za-z0-9_]+/ {
      s = $0
      sub(/^.*fn[[:space:]]+/, "", s)
      sub(/[^A-Za-z0-9_].*$/, "", s)
      print s
      pending = 0
    }
  '
}

# #[test] の付いた関数の行の範囲（開始 終了 名前）を出す（標準入力から）
test_ranges() {
  awk '
    /^[[:space:]]*#\[test\]/ { if (!pending) { start = NR }; pending = 1; next }
    pending && /^[[:space:]]*(pub[^ ]* )?(async )?fn[[:space:]]+[A-Za-z0-9_]+/ {
      ind = $0
      sub(/[^[:space:]].*$/, "", ind)
      name = $0
      sub(/^.*fn[[:space:]]+/, "", name)
      sub(/[^A-Za-z0-9_].*$/, "", name)
      pending = 0
      infn = 1
      next
    }
    infn && index($0, ind "}") == 1 && substr($0, length(ind) + 1, 1) == "}" {
      print start, NR, name
      infn = 0
    }
  '
}

# 1) 72cceec にあったテストの名前が今も残っているか（ファイルごと）
git -C "${repo}" ls-tree -r --name-only "${base}" -- crates | grep '\.rs$' > "${d}/old_files.txt"
old_total=0
while IFS= read -r f; do
  git -C "${repo}" show "${base}:${f}" | test_names | sort -u > "${d}/old_names.txt"
  n_old="$(wc -l < "${d}/old_names.txt" | tr -d ' ')"
  [ "${n_old}" -eq 0 ] && continue
  old_total=$((old_total + n_old))
  if [ -f "${repo}/${f}" ]; then
    test_names < "${repo}/${f}" | sort -u > "${d}/new_names.txt"
  else
    : > "${d}/new_names.txt"
  fi
  while IFS= read -r name; do
    [ -z "${name}" ] && continue
    fail "${f} のテスト ${name} が今は無い"
  done < <(comm -23 "${d}/old_names.txt" "${d}/new_names.txt")
done < "${d}/old_files.txt"

if [ "${old_total}" -eq 0 ]; then
  fail "${base} の crates に #[test] の付いた関数が 1 つも見つからない"
fi

# 2) 差分の中で、前からあるテストの中の行を消す・書き換える・緩める変更が無いか
git -C "${repo}" diff -U0 "${base}" -- crates > "${d}/diff.txt"

allow_file="crates/kantoku-cli/tests/agent_runs_cli.rs"
a_old='assert!(p.contains("2026-12-09"), "{p}");'
a_new='assert!(p.contains("2099-12-31"), "{p}");'
b_old='let text = std::fs::read_to_string(&path).unwrap().replace("deadline: 2026-12-09", "deadline: 2020-01-01");'
b_new='let text = std::fs::read_to_string(&path).unwrap().replace("deadline: 2099-12-31", "deadline: 2020-01-01");'

# 変わった .rs ファイルの、前のテストの範囲を作る
grep -E '^\+\+\+ |^--- ' "${d}/diff.txt" | sed -E 's#^(\+\+\+|---) [ab]/##' | grep '\.rs$' | sort -u > "${d}/changed_rs.txt"
: > "${d}/ranges.txt"
while IFS= read -r f; do
  if git -C "${repo}" cat-file -e "${base}:${f}" 2>/dev/null; then
    git -C "${repo}" show "${base}:${f}" | test_ranges | while IFS= read -r line; do
      printf '%s\t%s\n' "${f}" "${line}"
    done >> "${d}/ranges.txt"
  fi
done < "${d}/changed_rs.txt"

# 足した行（許す書き換えの相手があるか）
added_has() {
  awk -v want="$2" -v file="$1" '
    /^\+\+\+ / { cur = $0; sub(/^\+\+\+ b\//, "", cur); next }
    /^--- / { next }
    cur == file && /^\+/ {
      s = substr($0, 2); sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s)
      if (s == want) { found = 1 }
    }
    END { exit found ? 0 : 1 }
  ' "${d}/diff.txt"
}
a_ok=0; b_ok=0
added_has "${allow_file}" "${a_new}" && a_ok=1
added_has "${allow_file}" "${b_new}" && b_ok=1

# 偽のエージェントが頼みを読む行（kantoku-prompt-not-arg の Q-e で認めた消し）。
# 「ファイル<TAB>行（前後の空白を除いたもの）」。どれもそのファイルで 1 回だけ数えない。
fa1='for a in "$@"; do last="$a"; done'
fa2='prompt="${{last#--print=}}"'
fb1='let worker_script = r##"for a in "$@"; do last="$a"; done'
fb2='prompt="${last#--print=}"'
{
  for f in crates/kantoku-core/tests/common/e2e.rs crates/kantoku-core/tests/parallel_parts.rs crates/kantoku-core/tests/clarify_and_notify.rs; do
    printf '%s\t%s\n' "${f}" "${fa1}"
    printf '%s\t%s\n' "${f}" "${fa2}"
  done
  printf '%s\t%s\n' crates/kantoku-core/tests/phase1_capabilities.rs "${fb1}"
  printf '%s\t%s\n' crates/kantoku-core/tests/phase1_capabilities.rs "${fb2}"
} > "${d}/fake_allow.txt"

awk -v ranges="${d}/ranges.txt" -v allow_file="${allow_file}" -v fake_allow="${d}/fake_allow.txt" \
    -v a_old="${a_old}" -v b_old="${b_old}" -v a_ok="${a_ok}" -v b_ok="${b_ok}" '
  BEGIN {
    FS = "\n"
    while ((getline l < fake_allow) > 0) { fk[l] = 1; fused[l] = 0 }
    n = 0
    while ((getline l < ranges) > 0) {
      split(l, t, "\t")
      split(t[2], r, " ")
      n++; rf[n] = t[1]; rs[n] = r[1] + 0; re[n] = r[2] + 0; rn[n] = r[3]
    }
    a_used = 0; b_used = 0
  }
  function intest(file, ln, strict,   i) {
    for (i = 1; i <= n; i++) {
      if (rf[i] != file) continue
      if (strict) { if (ln >= rs[i] && ln < re[i]) return rn[i] }
      else { if (ln >= rs[i] && ln <= re[i]) return rn[i] }
    }
    return ""
  }
  /^--- / { oldf = $0; sub(/^--- a\//, "", oldf); next }
  /^\+\+\+ / { next }
  /^diff --git / { oldf = ""; next }
  /^@@ / {
    h = $0
    sub(/^@@ -/, "", h)
    sub(/ .*$/, "", h)
    split(h, hp, ",")
    ostart = hp[1] + 0
    ocount = (hp[2] == "") ? 1 : hp[2] + 0
    oln = ostart
    next
  }
  /^-/ {
    if (oldf ~ /\.rs$/) {
      tn = intest(oldf, oln, 0)
      s = substr($0, 2); sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s)
      key = oldf "\t" s
      if ((key in fk) && fused[key] == 0) { fused[key] = 1 }
      else if (tn != "") {
        if (oldf == allow_file && s == a_old && a_ok == 1 && a_used == 0) { a_used = 1 }
        else if (oldf == allow_file && s == b_old && b_ok == 1 && b_used == 0) { b_used = 1 }
        else { printf "NG: %s のテスト %s の中の行を消した・書き換えた: %s\n", oldf, tn, s }
      } else if (s ~ /assert/ && oldf ~ /(^|\/)tests\//) {
        printf "NG: %s の assert の行を消した・書き換えた: %s\n", oldf, s
      }
    }
    oln++
    next
  }
  /^\+/ {
    if (oldf ~ /\.rs$/) {
      s = substr($0, 2)
      pos = (ocount == 0) ? ostart : ostart
      tn = intest(oldf, pos, ocount == 0)
      if (tn != "" && s ~ /(^|[^A-Za-z0-9_])return([^A-Za-z0-9_]|$)|#\[ignore|should_panic|catch_unwind|process::exit/) {
        printf "NG: %s のテスト %s に、落ちても通るようにする行を足した: %s\n", oldf, tn, s
      }
    }
    next
  }
' "${d}/diff.txt" > "${d}/diff_ng.txt"

if [ -s "${d}/diff_ng.txt" ]; then
  cat "${d}/diff_ng.txt"
  ng=1
fi

# 前からあるテストに #[ignore] を足していないか（属性は関数の前に付く）
if grep -nE '^\+.*#\[ignore' "${d}/diff.txt" >/dev/null; then
  fail "差分に #[ignore] を足した行がある"
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "ok: ${base} のテスト ${old_total} 本の名前が全部残り、前からあるテストの確かめを消す・緩める変更が無い"
exit 0
