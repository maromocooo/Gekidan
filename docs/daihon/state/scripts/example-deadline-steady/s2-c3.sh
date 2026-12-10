#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s2-c3
# def-hash: sha256:1aec894ed85bf69c948745b0e7815652d81cf3e1c8dc2b0dfd47eb3c0ffe8e8c
#
# 比べる元の commit にあった #[test] の関数の名前が今も全部残っていて、
# 前からあるテストの変更が期限の日付の値だけ（assert を消す・期待を緩める変更が無い）かを確かめる。
# Kantoku の script-start-busy-retry の直し（commit 876a9fc）で消えた行は、変更の確かめから除く。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

ng=0
fail() { echo "NG: $1"; ng=1; }

# #[test] の付いた関数の名前を標準入力から抜き出す（間に別の属性やコメントがあってもよい）
test_names() {
  awk '
    /^[[:space:]]*#\[test\]/ { pending = 1; sub(/^[[:space:]]*#\[test\]/, "") }
    pending {
      if (match($0, /fn[[:space:]]+[A-Za-z_][A-Za-z0-9_]*/)) {
        s = substr($0, RSTART, RLENGTH); sub(/^fn[[:space:]]+/, "", s); print s; pending = 0
      }
    }
  '
}

# 日付の値を目印に置き換える（日付の値だけの変更を同じ行とみなすため）
normalize() {
  sed -E -e 's/[0-9]{4}-[0-9]{2}-[0-9]{2}/<DATE>/g' \
         -e 's/from_ymd_opt\([[:space:]]*[0-9]+[[:space:]]*,[[:space:]]*[0-9]+[[:space:]]*,[[:space:]]*[0-9]+[[:space:]]*\)/from_ymd_opt(<DATE>)/g' \
         -e 's/[[:space:]]+$//'
}

# 統一差分（.rs だけ）から、ファイルごとに「ファイル<TAB>行」で消えた行・足した行を出す
diff_lines() { # $1 = - か +
  awk -v sign="$1" '
    /^diff --git / { file = ""; next }
    /^\+\+\+ / { f = $0; sub(/^\+\+\+ (b\/)?/, "", f); if (f != "/dev/null") file = f; next }
    /^--- / { f = $0; sub(/^--- (a\/)?/, "", f); if (f != "/dev/null") file = f; next }
    file !~ /\.rs$/ { next }
    substr($0, 1, 1) == sign { print file "\t" substr($0, 2) }
  '
}

check_repo() { # $1 = リポジトリ, $2 = 比べる元, $3 = 除く commit（空なら無し）, 残り = パス
  repo="$1"; base="$2"; skip="$3"; shift 3
  if ! git -C "${repo}" cat-file -e "${base}^{commit}" 2>/dev/null; then
    fail "${repo} に比べる元の commit ${base} が無い"
    return
  fi
  w="${d}/${repo}"
  mkdir -p "${w}"

  # 1) テストの名前: 比べる元と今（作業中のファイル）
  : > "${w}/base-names"
  git -C "${repo}" ls-tree -r --name-only "${base}" -- "$@" | grep '\.rs$' > "${w}/base-files" || true
  while IFS= read -r f; do
    git -C "${repo}" show "${base}:${f}" | test_names >> "${w}/base-names"
  done < "${w}/base-files"
  : > "${w}/now-names"
  for p in "$@"; do
    [ -e "${repo}/${p}" ] || continue
    find "${repo}/${p}" -type f -name '*.rs' | while IFS= read -r f; do
      test_names < "${f}"
    done >> "${w}/now-names"
  done
  sort -u "${w}/base-names" > "${w}/base-sorted"
  sort -u "${w}/now-names" > "${w}/now-sorted"
  if [ ! -s "${w}/base-sorted" ]; then
    fail "${repo} の比べる元 ${base} に #[test] の関数が 1 つも見つからない"
  fi
  comm -23 "${w}/base-sorted" "${w}/now-sorted" > "${w}/missing"
  if [ -s "${w}/missing" ]; then
    fail "${repo} で比べる元にあったテストが消えた: $(tr '\n' ' ' < "${w}/missing")"
  fi

  # 2) 消えた行は、日付の値だけを変えた行（同じファイルに、日付を除いて同じ行が足されている）でなければならない
  git -C "${repo}" diff "${base}" -- "$@" > "${w}/diff"
  diff_lines - < "${w}/diff" > "${w}/removed"
  diff_lines + < "${w}/diff" > "${w}/added"
  : > "${w}/skip"
  if [ -n "${skip}" ]; then
    git -C "${repo}" show --format= "${skip}" | diff_lines - > "${w}/skip"
  fi
  normalize < "${w}/added" | sort -u > "${w}/added-norm"
  : > "${w}/bad"
  while IFS= read -r line; do
    body="${line#*	}"
    case "${body}" in
      *[![:space:]]*) ;;
      *) continue ;;
    esac
    if grep -Fxq -- "${line}" "${w}/skip"; then
      continue
    fi
    n="$(printf '%s\n' "${line}" | normalize)"
    if ! grep -Fxq -- "${n}" "${w}/added-norm"; then
      printf '%s\n' "${line}" >> "${w}/bad"
    fi
  done < "${w}/removed"
  if [ -s "${w}/bad" ]; then
    while IFS= read -r b; do
      case "${b#*	}" in
        *assert*) fail "${repo} で assert の行が消えた（日付の値だけの変更ではない）: ${b}" ;;
        *) fail "${repo} で日付の値だけではない変更がある: ${b}" ;;
      esac
    done < "${w}/bad"
  fi

  # 3) 期待を緩める変更: テストを止める #[ignore] を足していない
  if grep -E '^[^	]*	[[:space:]]*#\[ignore' "${w}/added" > "${w}/ignore"; then
    fail "${repo} でテストを止める #[ignore] が足された: $(head -n 1 "${w}/ignore")"
  fi
}

check_repo Daihon bed8a4a "" crates
check_repo Kantoku 72cceec 876a9fc crates
check_repo Sakka b23339f "" src tests

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: 比べる元のテストの名前は全部残り、前からあるテストの変更は日付の値だけ"
exit 0
