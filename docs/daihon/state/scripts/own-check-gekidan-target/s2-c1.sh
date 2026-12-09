#!/usr/bin/env bash
# daihon-check: own-check-gekidan-target/s2-c1
# def-hash: sha256:d39732532d3b887cef4926b048dc29f6b4d4dd8e1357c6c3fdd5f160eb9d038e
# 写し（ビルドの置き場を作業中のフォルダと共有する）の中で gekidan-build-info/s1-c1.sh を走らせても、
# 作業中のフォルダの target/release/gekidan の中身が変わらず、build-info の最後の行が「いまのソースと: 同じ」のままか確かめる。
# 後片づけ: 写しを消す。中身が変わってしまったときは、走らせる前の実行ファイルに戻す（次の回が同じ前提で走れるように）。
set -u

ROOT="$(pwd)"
R="${ROOT}/target/release/gekidan"

if [ ! -x "${R}" ]; then
  echo "${R} が無いので実行できない" >&2
  exit 77
fi
pre_last="$("${R}" build-info 2>/dev/null | awk 'END { print }')"
case "${pre_last}" in
  *同じ*) ;;
  *) echo "走らせる前の build-info の最後の行に「同じ」が無いので実行できない: ${pre_last}" >&2; exit 77 ;;
esac

d="$(mktemp -d)"
C=""
tmp_made=0
[ -d "${ROOT}/.tmp" ] || tmp_made=1

cleanup() {
  [ -n "${C}" ] && rm -rf "${C}"
  # 実行ファイルが変わっていたら、走らせる前のものに戻す
  if [ -f "${d}/gekidan.bak" ]; then
    now="$(cksum < "${R}" 2>/dev/null)"
    if [ "${now}" != "${before}" ]; then
      cp -p "${d}/gekidan.bak" "${R}.restore.$$" && mv -f "${R}.restore.$$" "${R}"
    fi
  fi
  if [ "${tmp_made}" -eq 1 ]; then
    rmdir "${ROOT}/.tmp" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

before="$(cksum < "${R}")"
cp -p "${R}" "${d}/gekidan.bak"

mkdir -p "${ROOT}/.tmp"
C="$(mktemp -d "${ROOT}/.tmp/try-own-target.XXXXXX")" || { echo "NG: 写しのフォルダを作れない"; exit 1; }

# scripts/ と gekidan/（gekidan/target を除く）を同じ場所関係で写す
cp -R "${ROOT}/scripts" "${C}/scripts" || { echo "NG: scripts/ を写せない"; exit 1; }
mkdir -p "${C}/gekidan"
find "${ROOT}/gekidan" -mindepth 1 -maxdepth 1 ! -name target -exec cp -R {} "${C}/gekidan/" \; \
  || { echo "NG: gekidan/ を写せない"; exit 1; }
ln -s "${ROOT}/target" "${C}/target" || { echo "NG: target のリンクを作れない"; exit 1; }

# 写しをカレントにして gekidan-build-info/s1-c1.sh を走らせる（終了コードは問わない）
(cd "${C}" && bash "${ROOT}/docs/daihon/state/scripts/gekidan-build-info/s1-c1.sh") >"${d}/inner.log" 2>&1
inner=$?

rm -rf "${C}"
C=""

after="$(cksum < "${R}" 2>/dev/null)"
post_last="$("${R}" build-info 2>/dev/null | awk 'END { print }')"

fail=0
if [ "${after}" != "${before}" ]; then
  echo "NG: 写しの中で s1-c1.sh（終了コード ${inner}）を走らせたら target/release/gekidan の中身が変わった（前: ${before} / 後: ${after}）"
  fail=1
fi
if [ "${post_last}" != "いまのソースと: 同じ" ]; then
  echo "NG: 走らせた後の build-info の最後の行が「いまのソースと: 同じ」でない: ${post_last}"
  fail=1
fi
[ "${fail}" -eq 0 ] || exit 1
exit 0
