#!/usr/bin/env bash
# daihon-check: serde-json-bump/s1-c1
# def-hash: sha256:362e0232d4cd46ca12f5d6cac00de12c90ac5446d47fdfcc52a4dc2e9a24843b
# 2 つの Cargo.lock の serde_json の版が、どれも 1.0.157 以上かを確かめる。
set -u

min="1.0.157"
fail=0

# [[package]] ごとに name と version を集め、name が serde_json の version を 1 行ずつ出す
read_versions() {
  awk '
    function flush() { if (inpkg && name == "serde_json" && ver != "") print ver; name = ""; ver = "" }
    /^\[\[package\]\][ \t]*$/ { flush(); inpkg = 1; next }
    /^\[/ { flush(); inpkg = 0; next }
    inpkg && /^name[ \t]*=/ { s = $0; sub(/^name[ \t]*=[ \t]*"/, "", s); sub(/".*$/, "", s); name = s; next }
    inpkg && /^version[ \t]*=/ { s = $0; sub(/^version[ \t]*=[ \t]*"/, "", s); sub(/".*$/, "", s); ver = s; next }
    END { flush() }
  ' "$1"
}

# 版の番号として比べる。$1 >= $2 なら 0 を返す（プレリリースは同じ番号の正式版より小さい）
ver_ge() {
  awk -v a="$1" -v b="$2" '
    function parse(v, out,   core, pre, n, i, p) {
      core = v; pre = ""
      sub(/\+.*$/, "", core)
      i = index(core, "-")
      if (i > 0) { pre = substr(core, i + 1); core = substr(core, 1, i - 1) }
      n = split(core, p, ".")
      for (i = 1; i <= 3; i++) {
        if (i > n || p[i] !~ /^[0-9]+$/) { if (i <= n) bad = 1; out[i] = (i <= n ? -1 : 0) } else out[i] = p[i] + 0
      }
      out[4] = (pre == "" ? 1 : 0)
    }
    BEGIN {
      bad = 0
      parse(a, x); parse(b, y)
      if (bad) exit 2
      for (i = 1; i <= 4; i++) { if (x[i] > y[i]) exit 0; if (x[i] < y[i]) exit 1 }
      exit 0
    }
  '
}

for f in Daihon/Cargo.lock gekidan/Cargo.lock; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  versions="$(read_versions "${f}")"
  if [ -z "${versions}" ]; then
    echo "NG: ${f} に name = \"serde_json\" の [[package]] の version が 1 つも無い"
    fail=1
    continue
  fi
  while IFS= read -r v; do
    [ -z "${v}" ] && continue
    if ver_ge "${v}" "${min}"; then
      echo "ok: ${f} serde_json ${v} >= ${min}"
    else
      echo "NG: ${f} の serde_json の版 ${v} が ${min} より小さい（または版として読めない）"
      fail=1
    fi
  done <<< "${versions}"
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
