#!/usr/bin/env bash
# daihon-check: serde-json-pin/s1-c2
# def-hash: sha256:eea56cf3f784f6043115566afe52df63f2ae4ec5c5416407cf73f0b2ef16ba8e
# Sakka/Cargo.toml の daihon-core の rev が Daihon の履歴にあり、その commit の Cargo.lock の serde_json が 1.0.157 以上か確かめる。
set -u

min="1.0.157"
fail=0

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if [ ! -f "Sakka/Cargo.toml" ]; then
  echo "NG: Sakka/Cargo.toml が無い"
  exit 1
fi

line="$(grep -E '^daihon-core' "Sakka/Cargo.toml" | head -n 1)"
if [ -z "${line}" ]; then
  echo "NG: Sakka/Cargo.toml に daihon-core で始まる行が無い"
  exit 1
fi
R="$(printf '%s\n' "${line}" | sed -n 's/.*rev[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p')"
if [ -z "${R}" ]; then
  echo "NG: daihon-core の行に rev の値が無い: ${line}"
  exit 1
fi
echo "R=${R}"

git -C Daihon cat-file -e "${R}^{commit}"
c1=$?
if [ "${c1}" -ne 0 ]; then
  echo "NG: git -C Daihon cat-file -e ${R}^{commit} の終了コードが ${c1}"
  fail=1
fi

git -C Daihon merge-base --is-ancestor "${R}" HEAD
c2=$?
if [ "${c2}" -ne 0 ]; then
  echo "NG: git -C Daihon merge-base --is-ancestor ${R} HEAD の終了コードが ${c2}"
  fail=1
fi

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
    function parse(s, out,   i, k, parts) {
      out[4] = ""
      sub(/\+.*$/, "", s)
      i = index(s, "-")
      if (i > 0) { out[4] = substr(s, i + 1); s = substr(s, 1, i - 1) }
      k = split(s, parts, ".")
      out[1] = (k >= 1 ? parts[1] : 0) + 0
      out[2] = (k >= 2 ? parts[2] : 0) + 0
      out[3] = (k >= 3 ? parts[3] : 0) + 0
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

if ! git -C Daihon show "${R}:Cargo.lock" > "${d}/Cargo.lock" 2>/dev/null; then
  echo "NG: git -C Daihon show ${R}:Cargo.lock が読めない"
  exit 1
fi

vers="$(read_versions "${d}/Cargo.lock")"
if [ -z "${vers}" ]; then
  echo "NG: ${R} の Cargo.lock に name = \"serde_json\" の [[package]] の version が 1 つも無い"
  exit 1
fi
for v in ${vers}; do
  if ver_ge "${v}" "${min}"; then
    echo "ok: ${R} の Cargo.lock の serde_json ${v} >= ${min}"
  else
    echo "NG: ${R} の Cargo.lock の serde_json ${v} が ${min} より小さい（または版として読めない）"
    fail=1
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
