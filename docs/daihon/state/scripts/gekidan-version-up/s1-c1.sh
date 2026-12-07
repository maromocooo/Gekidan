#!/usr/bin/env bash
# daihon-check: gekidan-version-up/s1-c1
# def-hash: sha256:45d1127e6820e210014e8e6b630062f79901578e5b47c1184ed9595ab79a3add
# 3 つの版（gekidan/Cargo.toml・gekidan/Cargo.lock の gekidan・Daihon/Cargo.toml）が
# 同じ値で、版の番号として 0.2.0 以上かを確かめる。
set -u

for f in gekidan/Cargo.toml gekidan/Cargo.lock Daihon/Cargo.toml; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が見つからない"
    exit 1
  fi
done

# [package] の version を読む
package_version() {
  awk '
    /^[[:space:]]*\[/ { in_pkg = ($0 ~ /^[[:space:]]*\[package\][[:space:]]*$/); next }
    in_pkg && /^[[:space:]]*version[[:space:]]*=/ {
      line = $0
      sub(/^[^=]*=[[:space:]]*"/, "", line)
      sub(/".*$/, "", line)
      print line
      exit
    }
  ' "$1"
}

# Cargo.lock の name = "gekidan" の [[package]] の version を読む
lock_version() {
  awk '
    /^[[:space:]]*\[\[package\]\]/ { in_pkg = 1; is_g = 0; next }
    /^[[:space:]]*\[/ { in_pkg = 0; next }
    in_pkg && /^[[:space:]]*name[[:space:]]*=[[:space:]]*"gekidan"[[:space:]]*$/ { is_g = 1; next }
    in_pkg && is_g && /^[[:space:]]*version[[:space:]]*=/ {
      line = $0
      sub(/^[^=]*=[[:space:]]*"/, "", line)
      sub(/".*$/, "", line)
      print line
      exit
    }
  ' "$1"
}

g_toml="$(package_version gekidan/Cargo.toml)"
g_lock="$(lock_version gekidan/Cargo.lock)"
d_toml="$(package_version Daihon/Cargo.toml)"

echo "gekidan/Cargo.toml: ${g_toml}"
echo "gekidan/Cargo.lock (gekidan): ${g_lock}"
echo "Daihon/Cargo.toml: ${d_toml}"

if [ -z "${g_toml}" ]; then echo "NG: gekidan/Cargo.toml の [package] の version が読めない"; exit 1; fi
if [ -z "${g_lock}" ]; then echo "NG: gekidan/Cargo.lock に name = \"gekidan\" の version が読めない"; exit 1; fi
if [ -z "${d_toml}" ]; then echo "NG: Daihon/Cargo.toml の [package] の version が読めない"; exit 1; fi

if [ "${g_toml}" != "${g_lock}" ] || [ "${g_toml}" != "${d_toml}" ]; then
  echo "NG: 版がそろっていない（gekidan/Cargo.toml=${g_toml}, gekidan/Cargo.lock=${g_lock}, Daihon/Cargo.toml=${d_toml}）"
  exit 1
fi

# 版の番号として 0.2.0 以上か（major.minor.patch を数で比べる。
# 本体が 0.2.0 と同じで pre-release 付き（例 0.2.0-alpha）は 0.2.0 より前とみなす）
ver="${g_toml}"
core="${ver%%+*}"
pre=""
case "${core}" in
  *-*) pre="${core#*-}"; core="${core%%-*}" ;;
esac
if ! printf '%s\n' "${core}" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
  echo "NG: 版 ${ver} が版の番号の形（数.数.数）になっていない"
  exit 1
fi
major="${core%%.*}"; rest="${core#*.}"
minor="${rest%%.*}"; patch="${rest#*.}"
major=$((10#${major})); minor=$((10#${minor})); patch=$((10#${patch}))

cmp=0
if [ "${major}" -ne 0 ]; then
  if [ "${major}" -gt 0 ]; then cmp=1; fi
elif [ "${minor}" -ne 2 ]; then
  if [ "${minor}" -gt 2 ]; then cmp=1; else cmp=-1; fi
elif [ "${patch}" -ne 0 ]; then
  cmp=1
else
  if [ -n "${pre}" ]; then cmp=-1; else cmp=0; fi
fi

if [ "${cmp}" -lt 0 ]; then
  echo "NG: 版 ${ver} が 0.2.0 より前"
  exit 1
fi

echo "OK: 3 つの版がどれも ${ver} で、0.2.0 以上"
exit 0
