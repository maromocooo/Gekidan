#!/usr/bin/env bash
# daihon-check: own-check-gekidan-target/s1-c2
# def-hash: sha256:fd1672c29857a28d424abafdec47db578e475ee3d9a4b272339be25a4d32559f
# gekidan をビルドする再実行用スクリプト（このシナリオのものを除く）が、
# scripts/build-gekidan.sh を打つより前に CARGO_TARGET_DIR をルートの target でない場所に決めて渡しているか。
# 続けて daihon validate の出力に、それらの V2-STATE-SCRIPT が無いか。
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからないので確かめられない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

grep -lE 'scripts/build-gekidan\.sh' docs/daihon/state/scripts/*/*.sh > "${d}/list.txt" 2>/dev/null

# scripts/build-gekidan.sh を実際に打つ行の行番号を出す（コメント行・echo の文字・[ -f ] ・文字列探しは除く）
RUN_RE='(^[[:space:]]*|\$\([[:space:]]*|[;&|!][[:space:]]*|(^|[^[:alnum:]_.-])(then|do|if|bash|sh|exec|time)[[:space:]]+)(\./)?scripts/build-gekidan\.sh'

fail=0
count=0
: > "${d}/targets.txt"
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  case "${f}" in
    */own-check-gekidan-target/*) continue ;;
  esac
  runs="$(grep -nE "${RUN_RE}" "${f}" | grep -vE '^[0-9]+:[[:space:]]*#' | cut -d: -f1)"
  [ -n "${runs}" ] || continue
  count=$((count + 1))
  printf '%s\n' "${f}" >> "${d}/targets.txt"
  for ln in ${runs}; do
    # その行より前（またはその行の先頭）で、CARGO_TARGET_DIR をルートの target でない値に決めて渡しているか
    res="$(awk -v n="${ln}" '
      function bad(v) {
        gsub(/["'"'"']/, "", v)
        sub(/[[:space:]].*$/, "", v)
        if (v == "") return 1
        if (v ~ /^(\$\{?ROOT\}?|\$\(pwd\)|\$\{?PWD\}?|\.)?\/?target\/?$/) return 1
        return 0
      }
      NR > n { exit }
      /^[[:space:]]*#/ { next }
      {
        line = $0
        if (NR == n) {
          # 同じ行の先頭に CARGO_TARGET_DIR=値 を付けて打つ形
          if (match(line, /CARGO_TARGET_DIR=[^[:space:]]+[[:space:]]+(bash[[:space:]]+|sh[[:space:]]+)?(\.\/)?scripts\/build-gekidan\.sh/)) {
            s = substr(line, RSTART + 17, RLENGTH - 17)
            if (!bad(s)) inline_ok = 1
          }
          next
        }
        if (match(line, /(^|[^[:alnum:]_])CARGO_TARGET_DIR=[^[:space:];]*/)) {
          s = substr(line, RSTART, RLENGTH)
          sub(/^.*CARGO_TARGET_DIR=/, "", s)
          if (bad(s)) { assigned = 0; exported_val = 0 } else { assigned = 1 }
          if (line ~ /export[[:space:]]+CARGO_TARGET_DIR=/) exported_val = assigned
        } else if (line ~ /export[[:space:]]+CARGO_TARGET_DIR([[:space:];]|$)/ && assigned) {
          exported_val = 1
        } else if (line ~ /unset[[:space:]]+CARGO_TARGET_DIR/) {
          assigned = 0; exported_val = 0
        }
      }
      END { if (inline_ok || exported_val) print "ok"; else print "ng" }
    ' "${f}")"
    if [ "${res}" != "ok" ]; then
      echo "NG: ${f} の ${ln} 行目で scripts/build-gekidan.sh を打つより前に、CARGO_TARGET_DIR をルートの target でない場所に決めて渡していない"
      fail=1
    fi
  done
done < "${d}/list.txt"

if [ "${count}" -eq 0 ]; then
  echo "NG: scripts/build-gekidan.sh を実際に打つ再実行用スクリプトが 1 つも無い"
  exit 1
fi

daihon validate > "${d}/validate.txt" 2>&1
while IFS= read -r f; do
  if grep -F "${f}" "${d}/validate.txt" | grep -qF 'V2-STATE-SCRIPT'; then
    echo "NG: daihon validate の出力に ${f} の V2-STATE-SCRIPT がある"
    fail=1
  fi
done < "${d}/targets.txt"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ビルドする再実行用スクリプト ${count} 本が、どれも自分用の置き場でビルドしていて、V2-STATE-SCRIPT も無い"
exit 0
