#!/usr/bin/env bash
# daihon-check: gekidan-test-steady/s1-c4
# def-hash: sha256:3b322a41ae8ee9acac5b42d72d971ad284d4dddbb0e0b8ae80e728e2dfb67e0b
# 3a3fd16 にあった gekidan のテストの名前が全部今も残っていて、
# テストのコードの差分に assert の行を消す・期待を緩める変更が無いことを確かめる。
set -u

base=3a3fd16

if ! git cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "このリポジトリに ${base} が無いので確かめられない" >&2
  exit 77
fi
if [ ! -d gekidan/src ]; then
  echo "NG: gekidan/src が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# テストのコードの行番号を出す awk。
# テストのコード = #[cfg(test)] の付いた mod の中の行と、#[test] の付いた関数の中の行。
cat > "${d}/region.awk" <<'EOF'
function count(s,   t, o, c) {
  t = s
  gsub(/'\{'|'\}'/, "", t)
  o = gsub(/\{/, "{", t); c = gsub(/\}/, "}", t)
  return o - c
}
{ line[NR] = $0 }
END {
  for (i = 1; i <= NR; i++) {
    s = line[i]
    if (s ~ /^[ \t]*#\[cfg\(test\)\][ \t]*$/) kind = "mod"
    else if (s ~ /^[ \t]*#\[test\][ \t]*$/) kind = "fn"
    else continue
    # 属性・空行・コメントを飛ばして、付いている項目の行を探す
    j = i + 1
    while (j <= NR && (line[j] ~ /^[ \t]*$/ || line[j] ~ /^[ \t]*#\[/ || line[j] ~ /^[ \t]*\/\//)) j++
    if (j > NR) continue
    if (kind == "mod" && line[j] !~ /^[ \t]*(pub(\([a-z]+\))?[ \t]+)?mod[ \t]/) continue
    if (kind == "fn" && line[j] !~ /(^|[ \t])fn[ \t]/) continue
    depth = 0; started = 0
    for (k = i; k <= NR; k++) {
      in_test[k] = 1
      if (k >= j) {
        depth += count(line[k])
        if (line[k] ~ /[{}]/) started = 1
        if (started && depth <= 0) break
        if (line[k] ~ /;[ \t]*$/ && !started) break
      }
    }
  }
  for (i = 1; i <= NR; i++) if (in_test[i]) print i
}
EOF

# #[test] の付いた関数の名前を出す awk
cat > "${d}/names.awk" <<'EOF'
/^[ \t]*#\[test\][ \t]*$/ { want = 1; next }
want && match($0, /fn[ \t]+[A-Za-z0-9_]+/) {
  s = substr($0, RSTART, RLENGTH); sub(/^fn[ \t]+/, "", s); print s; want = 0; next
}
want && /^[ \t]*(#\[|\/\/|$)/ { next }
{ want = 0 }
EOF

# 差分の行を、テストのコードかどうかで分ける awk
# 出力: 種類（T- / T+）、ファイル、行番号、行の中身（タブ区切り）
cat > "${d}/cls.awk" <<'EOF'
FILENAME == ARGV[1] { oldt[$1] = 1; next }
FILENAME == ARGV[2] { newt[$1] = 1; next }
/^@@/ {
  split($2, a, ","); o = substr(a[1], 2) + 0
  split($3, b, ","); n = substr(b[1], 2) + 0
  next
}
/^(--- |\+\+\+ |diff |index |new file|deleted file|old mode|new mode|similarity|rename |\\)/ { next }
/^-/ { if (oldt[o]) printf "T-\t%s\t%d\t%s\n", f, o, substr($0, 2); o++; next }
/^\+/ { if (newt[n]) printf "T+\t%s\t%d\t%s\n", f, n, substr($0, 2); n++; next }
EOF

ng=0

# 1. 3a3fd16 にあったテストの名前が全部今も残っている
git ls-tree -r --name-only "${base}" -- gekidan/src > "${d}/oldfiles"
: > "${d}/nowall"
for f in gekidan/src/*.rs gekidan/src/*/*.rs; do
  [ -f "${f}" ] || continue
  awk -f "${d}/names.awk" "${f}" >> "${d}/nowall"
done
old_count=0
while IFS= read -r f; do
  case "${f}" in *.rs) ;; *) continue ;; esac
  git show "${base}:${f}" > "${d}/old.rs"
  awk -f "${d}/names.awk" "${d}/old.rs" > "${d}/oldnames"
  while IFS= read -r t; do
    [ -n "${t}" ] || continue
    old_count=$((old_count + 1))
    found=0
    if [ -f "${f}" ] && awk -f "${d}/names.awk" "${f}" | grep -qx -- "${t}"; then
      found=1
    elif grep -qx -- "${t}" "${d}/nowall"; then
      found=1
    fi
    if [ "${found}" -ne 1 ]; then
      echo "NG: ${base} の ${f} にあったテスト ${t} が今の gekidan/src に無い"
      ng=1
    fi
  done < "${d}/oldnames"
done < "${d}/oldfiles"
if [ "${old_count}" -eq 0 ]; then
  echo "NG: ${base} の gekidan/src から #[test] の関数が 1 つも読めなかった"
  exit 1
fi
echo "old-tests=${old_count}"

# 2. テストのコードの差分を取り出す（消えた行は 3a3fd16 のファイルで、足した行は今のファイルで決める）
: > "${d}/tdiff"
git diff --name-only "${base}" -- gekidan/src > "${d}/changed"
while IFS= read -r f; do
  case "${f}" in *.rs) ;; *) continue ;; esac
  if git cat-file -e "${base}:${f}" 2>/dev/null; then
    git show "${base}:${f}" > "${d}/old.rs"
  else
    : > "${d}/old.rs"
  fi
  if [ -f "${f}" ]; then cp "${f}" "${d}/new.rs"; else : > "${d}/new.rs"; fi
  awk -f "${d}/region.awk" "${d}/old.rs" > "${d}/ro"
  awk -f "${d}/region.awk" "${d}/new.rs" > "${d}/rn"
  git diff -U0 --no-color --no-ext-diff "${base}" -- "${f}" > "${d}/d"
  awk -v f="${f}" -f "${d}/cls.awk" "${d}/ro" "${d}/rn" "${d}/d" >> "${d}/tdiff"
done < "${d}/changed"

removed=$(awk -F '\t' '$1 == "T-"' "${d}/tdiff" | wc -l | tr -d ' ')
added=$(awk -F '\t' '$1 == "T+"' "${d}/tdiff" | wc -l | tr -d ' ')
echo "test-lines removed=${removed} added=${added}"

# 3. 消えたテストの行のうち、assert・unwrap・expect・? を含むものは、
#    同じファイルのテストのコードに同じ中身の行が足されていない（動かしただけでない）なら、
#    assert を消した・期待を緩めた変更として落とす。
awk -F '\t' '
  function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
  $1 == "T+" { add[$2 SUBSEP trim($4)]++ ; next }
  $1 == "T-" { rem[++nr] = $0 }
  END {
    for (i = 1; i <= nr; i++) {
      split(rem[i], x, "\t")
      body = trim(x[4])
      if (body ~ /^\/\//) continue
      if (body !~ /assert|\.unwrap\(|\.expect\(|\?[;)]|\?\.|\?$/) continue
      key = x[2] SUBSEP body
      if (add[key] > 0) { add[key]--; continue }
      printf "%s:%s: %s\n", x[2], x[3], body
    }
  }
' "${d}/tdiff" > "${d}/weak"
if [ -s "${d}/weak" ]; then
  while IFS= read -r l; do
    echo "NG: テストのコードから assert か unwrap などのある行が消えた・書き換わった: ${l}"
  done < "${d}/weak"
  ng=1
fi

# 4. 足したテストの行に、テストを飛ばす・落ちても通るようにする書き方が無い
awk -F '\t' '$1 == "T+" && ($4 ~ /#\[ignore/ || $4 ~ /#\[should_panic/ || $4 ~ /catch_unwind/) { printf "%s:%s: %s\n", $2, $3, $4 }' "${d}/tdiff" > "${d}/skip"
if [ -s "${d}/skip" ]; then
  while IFS= read -r l; do
    echo "NG: テストのコードに、飛ばす・落ちても通るようにする書き方が足された: ${l}"
  done < "${d}/skip"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "ok: ${base} のテスト ${old_count} 個の名前が全部残り、テストのコードの差分に assert を消す・期待を緩める変更が無い"
exit 0
