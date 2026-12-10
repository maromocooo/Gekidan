#!/usr/bin/env bash
# daihon-check: gekidan-version-up/s1-c1
# def-hash: sha256:2b8bf5b644a8671bf5f840f985bfb16647aadcb0b19d91a2ef1868541d46dfe8
# gekidan/Cargo.toml・gekidan/Cargo.lock（gekidan）・Daihon/Cargo.toml の版が同じで、0.2.1 以上かを確かめる。
set -u

min="0.2.1"

for f in gekidan/Cargo.toml gekidan/Cargo.lock Daihon/Cargo.toml; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が見つからない"
    exit 1
  fi
done

# Cargo.toml の [package] の version
pkg_version() {
  awk '
    /^[[:space:]]*\[/ {
      sec = $0
      gsub(/[[:space:]]/, "", sec)
      inpkg = (sec == "[package]")
      next
    }
    inpkg && /^[[:space:]]*version[[:space:]]*=/ {
      line = $0
      sub(/^[^=]*=[[:space:]]*/, "", line)
      sub(/[[:space:]]*(#.*)?$/, "", line)
      gsub(/"/, "", line)
      print line
      exit
    }
  ' "$1"
}

# Cargo.lock の name = "gekidan" の [[package]] の version
lock_version() {
  awk -v want="$2" '
    function flush() {
      if (name == want && ver != "" && !done) { print ver; done = 1 }
    }
    /^[[:space:]]*\[/ {
      flush()
      sec = $0
      gsub(/[[:space:]]/, "", sec)
      inpkg = (sec == "[[package]]")
      name = ""; ver = ""
      next
    }
    inpkg && /^[[:space:]]*name[[:space:]]*=/ {
      v = $0; sub(/^[^=]*=[[:space:]]*/, "", v); sub(/[[:space:]]*$/, "", v); gsub(/"/, "", v); name = v
      next
    }
    inpkg && /^[[:space:]]*version[[:space:]]*=/ {
      v = $0; sub(/^[^=]*=[[:space:]]*/, "", v); sub(/[[:space:]]*$/, "", v); gsub(/"/, "", v); ver = v
      next
    }
    END { flush() }
  ' "$1"
}

v_toml="$(pkg_version gekidan/Cargo.toml)"
v_lock="$(lock_version gekidan/Cargo.lock gekidan)"
v_daihon="$(pkg_version Daihon/Cargo.toml)"

echo "gekidan/Cargo.toml: ${v_toml}"
echo "gekidan/Cargo.lock (gekidan): ${v_lock}"
echo "Daihon/Cargo.toml: ${v_daihon}"

if [ -z "${v_toml}" ]; then
  echo "NG: gekidan/Cargo.toml の [package] に version が無い"
  exit 1
fi
if [ -z "${v_lock}" ]; then
  echo "NG: gekidan/Cargo.lock に name = \"gekidan\" の [[package]] の version が無い"
  exit 1
fi
if [ -z "${v_daihon}" ]; then
  echo "NG: Daihon/Cargo.toml の [package] に version が無い"
  exit 1
fi

if [ "${v_toml}" != "${v_lock}" ] || [ "${v_toml}" != "${v_daihon}" ]; then
  echo "NG: 3 つの版がそろっていない（gekidan/Cargo.toml=${v_toml}, gekidan/Cargo.lock=${v_lock}, Daihon/Cargo.toml=${v_daihon}）"
  exit 1
fi

# 版の番号として比べる（semver: 数字の部分を順に比べ、同じなら pre-release 付きは小さい）
# 結果: -1 / 0 / 1 を出す。形が版の番号でなければ "bad"。
cmp_version() {
  awk -v a="$1" -v b="$2" '
    function core(s) { sub(/\+.*$/, "", s); sub(/-.*$/, "", s); return s }
    function pre(s)  { sub(/\+.*$/, "", s); if (index(s, "-") == 0) return ""; sub(/^[^-]*-/, "", s); return s }
    BEGIN {
      ca = core(a); cb = core(b)
      if (ca !~ /^[0-9]+(\.[0-9]+)*$/ || cb !~ /^[0-9]+(\.[0-9]+)*$/) { print "bad"; exit }
      na = split(ca, pa, "."); nb = split(cb, pb, ".")
      n = (na > nb) ? na : nb
      for (i = 1; i <= n; i++) {
        x = (i <= na) ? pa[i] + 0 : 0
        y = (i <= nb) ? pb[i] + 0 : 0
        if (x < y) { print -1; exit }
        if (x > y) { print 1; exit }
      }
      ra = pre(a); rb = pre(b)
      if (ra == "" && rb == "") { print 0; exit }
      if (ra != "" && rb == "") { print -1; exit }
      if (ra == "" && rb != "") { print 1; exit }
      if (ra < rb) { print -1 } else if (ra > rb) { print 1 } else { print 0 }
    }
  '
}

c="$(cmp_version "${v_toml}" "${min}")"
if [ "${c}" = "bad" ]; then
  echo "NG: 版 ${v_toml} を版の番号として読めない"
  exit 1
fi
if [ "${c}" = "-1" ]; then
  echo "NG: 版 ${v_toml} が ${min} より小さい"
  exit 1
fi

echo "OK: 3 つの版がどれも ${v_toml} で、${min} 以上"
exit 0
