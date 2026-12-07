#!/usr/bin/env bash
# daihon-check: serde-json-pin/s1-c1
# def-hash: sha256:e7397fa86e3a08763ba84bf3733b2cffac7679915789ef5d6b832a3f9fcac72d
# Kantoku/Cargo.lock と Sakka/Cargo.lock の serde_json の版が、どれも 1.0.157 以上か確かめる。
set -u

min="1.0.157"
fail=0

# [[package]] ごとに name と version を組にし、name が serde_json の version を出す
read_versions() {
  awk '
    /^\[\[package\]\]/ { if (n == "serde_json" && v != "") print v; n = ""; v = ""; inpkg = 1; next }
    /^\[/ { if (n == "serde_json" && v != "") print v; n = ""; v = ""; inpkg = 0; next }
    inpkg && /^name = "/ { s = $0; sub(/^name = "/, "", s); sub(/".*$/, "", s); n = s; next }
    inpkg && /^version = "/ { s = $0; sub(/^version = "/, "", s); sub(/".*$/, "", s); v = s; next }
    END { if (n == "serde_json" && v != "") print v }
  ' "$1"
}

# 版の番号として比べて ${1} >= ${2} なら 0（semver の pre-release は同じ本体の版より小さいとみなす）
ver_ge() {
  awk -v a="$1" -v b="$2" '
    function parse(s, out,   base, pre, i, k, parts) {
      pre = ""
      sub(/\+.*$/, "", s)
      i = index(s, "-")
      if (i > 0) { pre = substr(s, i + 1); s = substr(s, 1, i - 1) }
      k = split(s, parts, ".")
      out[1] = (k >= 1 ? parts[1] : 0) + 0
      out[2] = (k >= 2 ? parts[2] : 0) + 0
      out[3] = (k >= 3 ? parts[3] : 0) + 0
      out[4] = pre
      out[5] = (s ~ /^[0-9]+(\.[0-9]+)*$/) ? 1 : 0
    }
    BEGIN {
      parse(a, x); parse(b, y)
      if (!x[5]) exit 2
      for (j = 1; j <= 3; j++) {
        if (x[j] > y[j]) exit 0
        if (x[j] < y[j]) exit 1
      }
      if (x[4] != "" && y[4] == "") exit 1
      exit 0
    }
  '
}

for f in "Kantoku/Cargo.lock" "Sakka/Cargo.lock"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  vers="$(read_versions "${f}")"
  if [ -z "${vers}" ]; then
    echo "NG: ${f} に name = \"serde_json\" の [[package]] の version が 1 つも無い"
    fail=1
    continue
  fi
  for v in ${vers}; do
    if ver_ge "${v}" "${min}"; then
      echo "ok: ${f} serde_json ${v} >= ${min}"
    else
      echo "NG: ${f} の serde_json ${v} が ${min} より小さい（または版として読めない）"
      fail=1
    fi
  done
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
