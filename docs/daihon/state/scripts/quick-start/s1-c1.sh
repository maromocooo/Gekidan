#!/usr/bin/env bash
# daihon-check: quick-start/s1-c1
# def-hash: sha256:5d0d35c3ed92b1d2621fdd26b6dc647a989378a7ce1699735c56c4c4ab2ea8c3
# .gitmodules の url が https で、README の Quick start の節が条件を満たすかを確かめる。
set -u

fail=0
ng() { echo "NG: $*"; fail=1; }

[ -f .gitmodules ] || { echo "NG: .gitmodules が無い"; exit 1; }
[ -f README.md ] || { echo "NG: README.md が無い"; exit 1; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 1. .gitmodules の url
git config -f .gitmodules --get-regexp '\.url$' | awk '{print $2}' > "${d}/urls"
n_urls="$(grep -c . "${d}/urls" || true)"
if [ "${n_urls}" -ne 3 ]; then
  ng "url の数が 3 でない: ${n_urls}"
fi
while IFS= read -r u; do
  case "${u}" in
    https://github.com/maromocooo/*) echo "OK: url ${u}" ;;
    *) ng "url が https://github.com/maromocooo/ で始まらない: ${u}" ;;
  esac
done < "${d}/urls"

# 2. Quick start の節を取り出す（コードブロックの中の # は見出しとみなさない）
awk '
  BEGIN { insec = 0; fence = 0; lvl = 0 }
  {
    line = $0
    if (!fence && match(line, /^#+[ \t]/)) {
      l = RLENGTH - 1
      title = substr(line, RLENGTH + 1)
      if (insec && l <= lvl) { insec = 0 }
      if (!insec && tolower(title) ~ /^quick[ -]?start/) { insec = 1; lvl = l; next }
    }
    if (line ~ /^[ \t]*(```|~~~)/) { fence = !fence }
    if (insec) print line
  }
' README.md > "${d}/section"

if [ ! -s "${d}/section" ]; then
  ng "README.md に Quick start の節が無い"
  exit 1
fi

# 節を、コードブロックの外（前・後）と中に分ける
awk -v pre="${d}/pre" -v post="${d}/post" -v code="${d}/code" -v cnt="${d}/count" '
  BEGIN { fence = 0; nblk = 0; printf "" > pre; printf "" > post; printf "" > code }
  {
    if ($0 ~ /^[ \t]*(```|~~~)/) {
      if (!fence) { fence = 1; nblk++ } else { fence = 0 }
      next
    }
    if (fence) { if (nblk == 1) print > code }
    else if (nblk == 0) print > pre
    else print > post
  }
  END { print nblk > cnt }
' "${d}/section"
nblk="$(cat "${d}/count")"

if [ "${nblk}" -ne 1 ]; then
  ng "Quick start の節のコードブロックの数が 1 でない: ${nblk}"
else
  echo "OK: コードブロックは 1 つ"
fi

# git と Rust が要ること（コードブロックの外の文に書いてある）
cat "${d}/pre" "${d}/post" > "${d}/prose"
if grep -qi 'git' "${d}/prose" && grep -qi 'rust' "${d}/prose"; then
  echo "OK: git と Rust が書いてある"
else
  ng "Quick start の節に git と Rust が要ることが書いてない"
fi

# コマンドの行数（空行と # で始まる注釈を除く）
grep -v '^[[:space:]]*$' "${d}/code" | grep -v '^[[:space:]]*#' > "${d}/cmds" || true
n_cmds="$(grep -c . "${d}/cmds" || true)"
if [ "${n_cmds}" -gt 5 ]; then
  ng "コマンドが 5 行を超える: ${n_cmds}"
elif [ "${n_cmds}" -eq 0 ]; then
  ng "コードブロックにコマンドが無い"
else
  echo "OK: コマンドは ${n_cmds} 行"
fi

first="$(head -n 1 "${d}/cmds" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
if [ "${first}" = "git clone --recurse-submodules https://github.com/maromocooo/Gekidan.git" ]; then
  echo "OK: 最初の行が clone の行"
else
  ng "最初の行が違う: ${first}"
fi

# 出てはいけない語
for w in 'sudo' '~/Gekidan' '$HOME/Gekidan' 'ANTHROPIC' 'OPENAI'; do
  if grep -qF -- "${w}" "${d}/section"; then
    ng "Quick start の節に ${w} がある"
  fi
done

# コードブロックのあとに、止まった所は見本の試験台でわざと作っていない所だと書いてある
if grep -q '試験台' "${d}/post" && grep -q 'わざと' "${d}/post" && grep -q '止ま' "${d}/post"; then
  echo "OK: 止まった所はわざと作っていない所だと書いてある"
else
  ng "コードブロックのあとに、止まった所が見本の試験台でわざと作っていない所だという説明が無い"
fi

exit "${fail}"
