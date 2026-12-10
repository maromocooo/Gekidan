#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s3-c2
# def-hash: sha256:0a71c17ffc981e286e76242daf1640834b567386cfd7fbbe98fd697cfe74f364
# Sakka/tests の #[test] の数（49 以上）、8316fc6 のテスト名が残っていること、#[ignore が無いことを確かめる。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if [ ! -d Sakka/tests ]; then
  echo "NG: Sakka/tests が無い"
  exit 1
fi
if ! git -C Sakka cat-file -e 8316fc6^{commit} 2>/dev/null; then
  echo "NG: Sakka に 8316fc6 の commit が無い"
  exit 1
fi

# #[test] の付いた関数の名前を取り出す（#[test] の行のあと、最初の fn の名前）
extract_names() {
  awk '
    /^[[:space:]]*#\[test\]/ { want = 1; next }
    want && /(^|[^A-Za-z0-9_])fn[[:space:]]+[A-Za-z_][A-Za-z0-9_]*/ {
      s = $0
      sub(/.*(^|[^A-Za-z0-9_])fn[[:space:]]+/, "", s)
      match(s, /^[A-Za-z_][A-Za-z0-9_]*/)
      print substr(s, RSTART, RLENGTH)
      want = 0
    }
  '
}

rc=0

# 1. 今の #[test] の数
count=0
for f in $(find Sakka/tests -name '*.rs' -type f); do
  n="$(grep -c '#\[test\]' "${f}")"
  count=$((count + n))
done
echo "今の #[test] の数: ${count}"
if [ "${count}" -lt 49 ]; then
  echo "NG: 今の Sakka/tests の #[test] の数が ${count} で、49 に足りない"
  rc=1
fi

# 2. 8316fc6 のテスト名がすべて今もある
find Sakka/tests -name '*.rs' -type f -exec cat {} + | extract_names | sort -u > "${d}/now.txt"
: > "${d}/old.txt"
for f in cli readme example_deadlines; do
  if ! git -C Sakka show "8316fc6:tests/${f}.rs" > "${d}/old-${f}.rs" 2>/dev/null; then
    echo "NG: 8316fc6:tests/${f}.rs を読めない"
    rc=1
    continue
  fi
  extract_names < "${d}/old-${f}.rs" >> "${d}/old.txt"
done
sort -u "${d}/old.txt" > "${d}/old-sorted.txt"
oldn="$(wc -l < "${d}/old-sorted.txt" | tr -d ' ')"
echo "8316fc6 の 3 つのファイルのテスト名: ${oldn} 個"
if [ "${oldn}" -eq 0 ]; then
  echo "NG: 8316fc6 の 3 つのファイルからテスト名を取り出せない"
  rc=1
fi
missing="$(comm -23 "${d}/old-sorted.txt" "${d}/now.txt" | tr '\n' ' ')"
if [ -n "${missing}" ]; then
  echo "NG: 8316fc6 にあったテストが今の Sakka/tests に無い: ${missing}"
  rc=1
fi

# 3. #[ignore が無い
gout="$(grep -rn '#\[ignore' Sakka/src Sakka/tests)"
gcode=$?
if [ -n "${gout}" ]; then
  printf '%s\n' "${gout}"
fi
echo "grep=${gcode}"
if [ -n "${gout}" ] || [ "${gcode}" -ne 1 ]; then
  echo "NG: grep '#[ignore' が grep=${gcode} で、出力が空でない、または 1 でない"
  rc=1
fi

exit "${rc}"
