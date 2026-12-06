#!/usr/bin/env bash
# daihon-check: version-set-pin/s2-c1
# def-hash: sha256:04f566a8cea85d3f8b503ee1625d72ee3034bcee30004bccbceb6b48a864f0a5
# Kantoku と Sakka の版が書いてある所を全部読み、どれも同じ値で 0.1.1 以上かを確かめる。
set -u

if command -v jq >/dev/null 2>&1; then
  json_get() { jq -r "$2 // empty" "$1" 2>/dev/null; }
elif command -v python3 >/dev/null 2>&1; then
  json_get() {
    python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
q = sys.argv[2]
v = d.get("version") if q == ".version" else d.get("packages", {}).get("", {}).get("version")
print(v if v is not None else "")
' "$1" "$2" 2>/dev/null
  }
else
  echo "jq も python3 も無いので JSON を読めない"
  exit 77
fi

# Cargo.toml の [package] の version
toml_pkg_version() {
  awk '
    /^[[:space:]]*\[/ { inpkg = ($0 ~ /^[[:space:]]*\[package\][[:space:]]*$/); next }
    inpkg && /^[[:space:]]*version[[:space:]]*=/ {
      s = $0; sub(/^[^=]*=[[:space:]]*"/, "", s); sub(/".*$/, "", s); print s; exit
    }
  ' "$1"
}

# Cargo.lock の name = "<名前>" の [[package]] の version
lock_pkg_version() {
  awk -v want="$2" '
    /^\[\[package\]\]/ { name = ""; next }
    /^name = "/ { s = $0; sub(/^name = "/, "", s); sub(/".*$/, "", s); name = s; next }
    /^version = "/ && name == want { s = $0; sub(/^version = "/, "", s); sub(/".*$/, "", s); print s; exit }
  ' "$1"
}

labels=()
values=()
fail=0
add() {
  labels+=("$1")
  values+=("$2")
  if [ -z "$2" ]; then
    echo "NG: $1 の version が読めない"
    fail=1
  fi
}

for c in crates/kantoku-cli crates/kantoku-core crates/kantoku-judge src-tauri; do
  f="Kantoku/${c}/Cargo.toml"
  if [ ! -f "${f}" ]; then echo "NG: ${f} が無い"; exit 1; fi
  add "${f} [package]" "$(toml_pkg_version "${f}")"
done

lock="Kantoku/Cargo.lock"
if [ ! -f "${lock}" ]; then echo "NG: ${lock} が無い"; exit 1; fi
for p in kantoku-cli kantoku-core kantoku-judge kantoku-app; do
  add "${lock} ${p}" "$(lock_pkg_version "${lock}" "${p}")"
done

for f in Kantoku/package.json Kantoku/package-lock.json Kantoku/src-tauri/tauri.conf.json; do
  if [ ! -f "${f}" ]; then echo "NG: ${f} が無い"; exit 1; fi
done
add "Kantoku/package.json .version" "$(json_get Kantoku/package.json '.version')"
add "Kantoku/package-lock.json .version" "$(json_get Kantoku/package-lock.json '.version')"
add "Kantoku/package-lock.json .packages[\"\"].version" "$(json_get Kantoku/package-lock.json '.packages[""].version')"
add "Kantoku/src-tauri/tauri.conf.json .version" "$(json_get Kantoku/src-tauri/tauri.conf.json '.version')"

if [ ! -f Sakka/Cargo.toml ]; then echo "NG: Sakka/Cargo.toml が無い"; exit 1; fi
if [ ! -f Sakka/Cargo.lock ]; then echo "NG: Sakka/Cargo.lock が無い"; exit 1; fi
add "Sakka/Cargo.toml [package]" "$(toml_pkg_version Sakka/Cargo.toml)"
add "Sakka/Cargo.lock sakka" "$(lock_pkg_version Sakka/Cargo.lock sakka)"

[ "${fail}" -eq 0 ] || exit 1

ref="${values[0]}"
i=0
while [ "${i}" -lt "${#values[@]}" ]; do
  echo "${labels[${i}]}: ${values[${i}]}"
  if [ "${values[${i}]}" != "${ref}" ]; then
    echo "NG: ${labels[${i}]} の版 ${values[${i}]} が ${labels[0]} の版 ${ref} と違う"
    fail=1
  fi
  i=$((i + 1))
done
[ "${fail}" -eq 0 ] || exit 1

# 版の番号として 0.1.1 以上か（数字.数字.数字 の先頭 3 つを数として比べる）
if ! printf '%s\n' "${ref}" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+([-+].*)?$'; then
  echo "NG: 版 ${ref} が版の番号の形になっていない"
  exit 1
fi
core="${ref%%[-+]*}"
IFS=. read -r ma mi pa <<EOF
${core}
EOF
ge=0
if [ "$((10#${ma}))" -gt 0 ]; then ge=1
elif [ "$((10#${ma}))" -eq 0 ]; then
  if [ "$((10#${mi}))" -gt 1 ]; then ge=1
  elif [ "$((10#${mi}))" -eq 1 ] && [ "$((10#${pa}))" -ge 1 ]; then
    ge=1
    # 0.1.1-xxx のようなプレリリースは 0.1.1 より前
    case "${ref#"${core}"}" in
      -*) [ "$((10#${pa}))" -eq 1 ] && ge=0 ;;
    esac
  fi
fi
if [ "${ge}" -ne 1 ]; then
  echo "NG: 版 ${ref} が 0.1.1 より小さい"
  exit 1
fi

echo "OK: ${#values[@]} か所の版がどれも ${ref} で、0.1.1 以上"
exit 0
