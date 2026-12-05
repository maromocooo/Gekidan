#!/usr/bin/env bash
# daihon-check: tool-build-info/s1-c2
# def-hash: sha256:5b4f370cb652258196a4fbe2e1b03832a1ee2965b089bfcd70c64bffeafd8092
# DAIHON_BUILD_SOURCE で写しを渡し、時刻・中身の変化と、無い場所での source_check を確かめる
set -u

command -v jq >/dev/null 2>&1 || { echo "jq が無い"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が無い"; exit 77; }
command -v daihon >/dev/null 2>&1 || { echo "daihon が PATH に無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# ソースの場所を聞く
daihon build-info --json >"${d}/base.json" 2>"${d}/base.err"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon build-info --json の終了コードが ${code}"
  cat "${d}/base.err"
  exit 1
fi
S="$(jq -r '.source' "${d}/base.json" 2>/dev/null)"
if [ -z "${S}" ] || [ "${S}" = "null" ] || [ ! -d "${S}" ]; then
  echo "NG: source がフォルダでない: ${S}"
  exit 1
fi

# git が無視していないファイルだけを写す
mkdir -p "${d}/src"
git -C "${S}" ls-files -z -co --exclude-standard >"${d}/files.lst" 2>/dev/null || {
  echo "NG: git ls-files が失敗した（${S}）"
  exit 1
}
while IFS= read -r -d '' f; do
  if [ -f "${S}/${f}" ] || [ -L "${S}/${f}" ]; then
    mkdir -p "${d}/src/$(dirname "${f}")"
    cp -P "${S}/${f}" "${d}/src/${f}"
  fi
done <"${d}/files.lst"

run() {
  # $1 = 回の番号、$2 = DAIHON_BUILD_SOURCE に渡す場所
  DAIHON_BUILD_SOURCE="$2" daihon build-info --json >"${d}/run$1.json" 2>"${d}/run$1.err"
  rc=$?
  if [ "${rc}" -ne 0 ]; then
    ng "$1 回目の終了コードが ${rc}"
    cat "${d}/run$1.err"
  fi
}

check_of() { jq -r '.source_check' "${d}/run$1.json" 2>/dev/null; }

# 1 回目: 写したまま
run 1 "${d}/src"

# 2 回目: 全部のファイルの時刻を 1 日先にする
ts="$(date -v+1d +%Y%m%d%H%M.%S 2>/dev/null || date -d '+1 day' +%Y%m%d%H%M.%S)"
find "${d}/src" -type f -exec touch -t "${ts}" {} +
run 2 "${d}/src"

# 3 回目: .rs のファイルを 1 つ選んで末尾に 1 行足す
rs="$(find "${d}/src" -type f -name '*.rs' | LC_ALL=C sort | head -n 1)"
if [ -z "${rs}" ]; then
  echo "NG: 写しの中に .rs のファイルが無い"
  exit 1
fi
cp -p "${rs}" "${d}/orig.rs"
if [ -s "${rs}" ] && [ "$(tail -c 1 "${rs}" | od -An -c | tr -d ' ')" != '\n' ]; then
  printf '\n' >>"${rs}"
fi
printf '// changed\n' >>"${rs}"
run 3 "${d}/src"

# 4 回目: 足した 1 行を消す（元の中身に戻す）
cp -p "${d}/orig.rs" "${rs}"
run 4 "${d}/src"

# 5 回目: 無い場所
run 5 "${d}/none"

expect="same same different same unknown"
i=1
for e in ${expect}; do
  got="$(check_of "${i}")"
  [ "${got}" = "${e}" ] || ng "${i} 回目の source_check が ${e} でない: ${got}"
  i=$((i + 1))
done

for i in 1 2; do
  t="$(jq -r '.source_hash_now | type' "${d}/run${i}.json" 2>/dev/null)"
  now="$(jq -r '.source_hash_now' "${d}/run${i}.json" 2>/dev/null)"
  h="$(jq -r '.source_hash' "${d}/run${i}.json" 2>/dev/null)"
  if [ "${t}" != "string" ] || [ "${now}" != "${h}" ]; then
    ng "${i} 回目の source_hash_now（${now}）が source_hash（${h}）と同じでない"
  fi
done

t5="$(jq -r '.source_hash_now | type' "${d}/run5.json" 2>/dev/null)"
[ "${t5}" = "null" ] || ng "5 回目の source_hash_now が null でない（${t5}）"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
