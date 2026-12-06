#!/usr/bin/env bash
# daihon-check: daihon-version-up/s1-c1
# def-hash: sha256:0ac5fcedc002036f006af50edae394d099154db3f25b4a8fdfccbefeb4322b83
# Daihon の daihon と daihon-core の版（cargo metadata と Cargo.lock の 4 つ）が同じで 0.1.1 以上か確かめる
set -u
export PATH="${HOME}/.cargo/bin:${PATH}"

command -v cargo >/dev/null 2>&1 || { echo "cargo が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
[ -f Daihon/Cargo.toml ] || { echo "NG: Daihon/Cargo.toml がない"; exit 1; }
[ -f Daihon/Cargo.lock ] || { echo "NG: Daihon/Cargo.lock がない"; exit 1; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! (cd Daihon && cargo metadata --no-deps --offline --format-version 1) > "${d}/meta.json" 2> "${d}/meta.err"; then
  echo "NG: cargo metadata が失敗した: $(tail -n 1 "${d}/meta.err")"
  exit 1
fi
jq -r '.packages[] | "\(.name) \(.version)"' "${d}/meta.json" > "${d}/pkgs.txt" || { echo "NG: jq で版を読めない"; exit 1; }

meta_daihon="$(awk '$1=="daihon"{print $2; exit}' "${d}/pkgs.txt")"
meta_core="$(awk '$1=="daihon-core"{print $2; exit}' "${d}/pkgs.txt")"

lock_ver() {
  awk -v want="$1" '
    /^\[\[package\]\]/ { inpkg=1; name=""; next }
    /^\[/ { inpkg=0; next }
    inpkg && /^name = / { n=$0; sub(/^name = "/, "", n); sub(/".*$/, "", n); name=n; next }
    inpkg && /^version = / && name==want { v=$0; sub(/^version = "/, "", v); sub(/".*$/, "", v); print v; exit }
  ' Daihon/Cargo.lock
}
lock_daihon="$(lock_ver daihon)"
lock_core="$(lock_ver daihon-core)"

echo "cargo metadata: daihon=${meta_daihon} daihon-core=${meta_core}"
echo "Cargo.lock: daihon=${lock_daihon} daihon-core=${lock_core}"

[ -n "${meta_daihon}" ] || { echo "NG: cargo metadata に daihon が出ない"; exit 1; }
[ -n "${meta_core}" ] || { echo "NG: cargo metadata に daihon-core が出ない"; exit 1; }
[ -n "${lock_daihon}" ] || { echo "NG: Cargo.lock に daihon の版がない"; exit 1; }
[ -n "${lock_core}" ] || { echo "NG: Cargo.lock に daihon-core の版がない"; exit 1; }

v="${meta_daihon}"
for x in "${meta_core}" "${lock_daihon}" "${lock_core}"; do
  if [ "${x}" != "${v}" ]; then
    echo "NG: 4 つの版がそろっていない (metadata daihon=${meta_daihon}, daihon-core=${meta_core}; lock daihon=${lock_daihon}, daihon-core=${lock_core})"
    exit 1
  fi
done

# 版の番号として 0.1.1 と比べる（semver: プレリリース付きは同じ番号の正式版より小さい）
core="${v%%+*}"
pre=""
case "${core}" in *-*) pre="${core#*-}"; core="${core%%-*}" ;; esac
IFS=. read -r ma mi pa rest <<< "${core}"
for n in "${ma:-}" "${mi:-}" "${pa:-}"; do
  case "${n}" in ''|*[!0-9]*) echo "NG: 版 ${v} を版の番号として読めない"; exit 1 ;; esac
done
ge=0
if [ "${ma}" -gt 0 ]; then ge=1
elif [ "${mi}" -gt 1 ]; then ge=1
elif [ "${mi}" -eq 1 ] && [ "${pa}" -gt 1 ]; then ge=1
elif [ "${mi}" -eq 1 ] && [ "${pa}" -eq 1 ] && [ -z "${pre}" ]; then ge=1
fi
if [ "${ge}" -ne 1 ]; then
  echo "NG: 版 ${v} が 0.1.1 より小さい"
  exit 1
fi
echo "OK: 4 つの版がどれも ${v} で 0.1.1 以上"
exit 0
