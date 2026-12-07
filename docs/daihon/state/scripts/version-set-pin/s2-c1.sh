#!/usr/bin/env bash
# daihon-check: version-set-pin/s2-c1
# def-hash: sha256:3d9a4094124c8936ba35d2403bb5b0b0c58e0a85becb53e5008b910faa9c102c
# Kantoku と Sakka の版が書いてある所を全部読み、どれも同じ値で 0.2.0 以上かを確かめる。
set -u

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いため、この環境では確かめられない"
  exit 77
fi

# Cargo.toml の [package] の version を読む
toml_pkg_version() {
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

# Cargo.lock の name = "<名前>" の [[package]] の version を読む
lock_pkg_version() {
  awk -v want="$2" '
    /^\[\[package\]\]/ { name = ""; next }
    /^name = "/ { n = $0; sub(/^name = "/, "", n); sub(/".*$/, "", n); name = n; next }
    /^version = "/ && name == want {
      v = $0; sub(/^version = "/, "", v); sub(/".*$/, "", v); print v; exit
    }
  ' "$1"
}

labels=()
values=()
fail=0

add() {
  labels+=("$1")
  values+=("$2")
  if [ -z "$2" ] || [ "$2" = "null" ]; then
    echo "NG: $1 の版が読めない"
    fail=1
  fi
}

for f in Kantoku/crates/kantoku-cli/Cargo.toml Kantoku/crates/kantoku-core/Cargo.toml \
         Kantoku/crates/kantoku-judge/Cargo.toml Kantoku/src-tauri/Cargo.toml Sakka/Cargo.toml; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"; fail=1; continue
  fi
  add "${f} [package].version" "$(toml_pkg_version "${f}")"
done

for n in kantoku-cli kantoku-core kantoku-judge kantoku-app; do
  if [ ! -f Kantoku/Cargo.lock ]; then
    echo "NG: Kantoku/Cargo.lock が無い"; fail=1; break
  fi
  add "Kantoku/Cargo.lock ${n}" "$(lock_pkg_version Kantoku/Cargo.lock "${n}")"
done
if [ -f Sakka/Cargo.lock ]; then
  add "Sakka/Cargo.lock sakka" "$(lock_pkg_version Sakka/Cargo.lock sakka)"
else
  echo "NG: Sakka/Cargo.lock が無い"; fail=1
fi

add "Kantoku/package.json .version" "$(jq -r '.version' Kantoku/package.json 2>/dev/null)"
add "Kantoku/package-lock.json .version" "$(jq -r '.version' Kantoku/package-lock.json 2>/dev/null)"
add "Kantoku/package-lock.json .packages[\"\"].version" "$(jq -r '.packages[""].version' Kantoku/package-lock.json 2>/dev/null)"
add "Kantoku/src-tauri/tauri.conf.json .version" "$(jq -r '.version' Kantoku/src-tauri/tauri.conf.json 2>/dev/null)"

for i in "${!labels[@]}"; do
  echo "${labels[$i]} = ${values[$i]}"
done

[ "${fail}" -eq 0 ] || exit 1

first="${values[0]}"
for i in "${!values[@]}"; do
  if [ "${values[$i]}" != "${first}" ]; then
    echo "NG: 版がそろっていない（${labels[0]} = ${first}、${labels[$i]} = ${values[$i]}）"
    exit 1
  fi
done

# 版の番号として 0.2.0 と比べる（major.minor.patch の数で比べる。+build は無視する）
cmp="$(awk -v a="${first}" -v b="0.2.0" '
  function num(s) { sub(/[^0-9].*$/, "", s); return (s == "" ? -1 : s + 0) }
  BEGIN {
    core = a; sub(/[-+].*$/, "", core)
    na = split(core, x, "."); split(b, y, ".")
    if (na < 1) { print "bad"; exit }
    for (i = 1; i <= 3; i++) {
      xi = (i <= na) ? num(x[i]) : 0
      if (xi < 0) { print "bad"; exit }
      yi = y[i] + 0
      if (xi > yi) { print "ge"; exit }
      if (xi < yi) { print "lt"; exit }
    }
    # 数の部分が 0.2.0 と同じでも、-rc.1 などのプレリリースは 0.2.0 より前
    if (a ~ /^[^+]*-/) { print "lt"; exit }
    print "ge"
  }')"

case "${cmp}" in
  ge) echo "どれも ${first} でそろっていて、0.2.0 以上"; exit 0 ;;
  lt) echo "NG: 版は ${first} でそろっているが、0.2.0 より小さい"; exit 1 ;;
  *)  echo "NG: 版 ${first} を版の番号として読めない"; exit 1 ;;
esac
