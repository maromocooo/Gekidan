#!/usr/bin/env bash
# daihon-check: fix-tool-fresh/s1-c2
# def-hash: sha256:12861d38d7a18bd7b638b3829f9d6278305c46dd9428681a079e648fe57df3a9
# kantoku build-info が KANTOKU_BUILD_SOURCE の写しを中身で比べる（時刻は見ない）ことを確かめる。
set -u

PATH="${PATH}:${HOME}/Gekidan/.tools/bin"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

fail() { echo "NG: $*"; exit 1; }

info="$(kantoku build-info --json 2>"${D}/err0")"
code=$?
[ "${code}" -eq 0 ] || { cat "${D}/err0"; fail "kantoku build-info --json の終了コードが ${code}"; }
S="$(printf '%s' "${info}" | jq -r .source)" || fail "build-info の出力が JSON でない"
[ -n "${S}" ] && [ "${S}" != "null" ] && [ -d "${S}" ] || fail "source が使えるフォルダでない: ${S}"

# git が無視していないファイルだけを $D/src に写す（時刻は写した時刻になる）
mkdir -p "${D}/src"
git -C "${S}" ls-files -co --exclude-standard -z > "${D}/list" || fail "git ls-files が失敗した"
while IFS= read -r -d '' f; do
  [ -f "${S}/${f}" ] || continue
  mkdir -p "${D}/src/$(dirname "${f}")"
  cp "${S}/${f}" "${D}/src/${f}" || fail "写せない: ${f}"
done < "${D}/list"

want_src="$(cd "${D}/src" && pwd -P)"

run() {
  # $1: 回の番号
  out="$(KANTOKU_BUILD_SOURCE="${D}/src" kantoku build-info --json 2>"${D}/err$1")"
  code=$?
  [ "${code}" -eq 0 ] || { cat "${D}/err$1"; fail "$1 回目の終了コードが ${code}"; }
  src="$(printf '%s' "${out}" | jq -r .source)" || fail "$1 回目の出力が JSON でない"
  [ -d "${src}" ] || fail "$1 回目の source がフォルダでない: ${src}"
  got_src="$(cd "${src}" && pwd -P)"
  [ "${got_src}" = "${want_src}" ] || fail "$1 回目の source が ${src}（期待は ${D}/src）"
  check="$(printf '%s' "${out}" | jq -r .source_check)"
  h="$(printf '%s' "${out}" | jq -r .source_hash)"
  hn="$(printf '%s' "${out}" | jq -r .source_hash_now)"
  echo "$1 回目: source_check=${check} source_hash=${h} source_hash_now=${hn}"
}

# 1 回目: 写したまま
run 1
[ "${check}" = "same" ] || fail "1 回目の source_check が ${check}（期待は same）"
[ "${hn}" = "${h}" ] || fail "1 回目の source_hash_now が source_hash と違う"

# 2 回目: 全部のファイルの時刻を 1 日先にする
ts="$(date -v+1d +%Y%m%d%H%M.%S 2>/dev/null || date -d '+1 day' +%Y%m%d%H%M.%S)"
find "${D}/src" -type f -exec touch -t "${ts}" {} + || fail "touch が失敗した"
run 2
[ "${check}" = "same" ] || fail "2 回目の source_check が ${check}（期待は same）"
[ "${hn}" = "${h}" ] || fail "2 回目の source_hash_now が source_hash と違う"

# 3 回目: .rs のファイルを 1 つ選んで末尾に 1 行足す
rs="$(find "${D}/src" -type f -name '*.rs' | LC_ALL=C sort | head -n 1)"
[ -n "${rs}" ] || fail "写しの中に .rs のファイルが無い"
cp "${rs}" "${D}/orig.rs"
printf '%s\n' '// changed' >> "${rs}"
run 3
[ "${check}" = "different" ] || fail "3 回目の source_check が ${check}（期待は different）"
[ "${hn}" != "${h}" ] || fail "3 回目の source_hash_now が source_hash と同じ"

# 4 回目: 足した 1 行を消す
cat "${D}/orig.rs" > "${rs}"
run 4
[ "${check}" = "same" ] || fail "4 回目の source_check が ${check}（期待は same）"

echo "OK"
exit 0
