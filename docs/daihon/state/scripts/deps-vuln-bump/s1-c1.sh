#!/usr/bin/env bash
# daihon-check: deps-vuln-bump/s1-c1
# def-hash: sha256:00418804923eae63324dc4b300471ea7738a8a4bcb8cf511a73e0d9f48590a3e
# Daihon・Kantoku・Sakka の Cargo.lock にある lru と libsqlite3-sys の版を確かめる。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

for dir in Daihon Kantoku Sakka; do
  if [ ! -d "${dir}" ]; then
    echo "フォルダが無い: ${dir}"
    exit 1
  fi
done

find Daihon Kantoku Sakka -name Cargo.lock \
  -not -path '*/target/*' -not -path '*/node_modules/*' | sort > "${d}/locks.txt"

echo "見つかった Cargo.lock:"
cat "${d}/locks.txt"

fail=0
for want in Daihon/Cargo.lock Kantoku/Cargo.lock Sakka/Cargo.lock; do
  if ! grep -qxF "${want}" "${d}/locks.txt"; then
    echo "NG: 見つからない: ${want}"
    fail=1
  fi
done

# $1 が $2 以上なら 0 を返す（数字を . で区切って比べる）
ver_ge() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    na = split(a, x, /[.+-]/); nb = split(b, y, /[.+-]/);
    n = (na > nb) ? na : nb;
    for (i = 1; i <= n; i++) {
      xi = (i <= na) ? x[i] + 0 : 0; yi = (i <= nb) ? y[i] + 0 : 0;
      if (xi > yi) exit 0;
      if (xi < yi) exit 1;
    }
    exit 0
  }'
}

kantoku_sqlite=0
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  echo "== ${f}"
  awk '
    /^\[\[package\]\]/ { n = ""; next }
    /^name = / { n = $3; gsub(/"/, "", n); next }
    /^version = / {
      v = $3; gsub(/"/, "", v);
      if (n == "lru" || n == "libsqlite3-sys") print n, v
    }
  ' "${f}" > "${d}/pkgs.txt"
  cat "${d}/pkgs.txt"
  while read -r name ver; do
    [ -n "${name}" ] || continue
    case "${name}" in
      lru) min="0.18.2" ;;
      libsqlite3-sys) min="0.39.0" ;;
      *) continue ;;
    esac
    if ! ver_ge "${ver}" "${min}"; then
      echo "NG: ${f} の ${name} ${ver} は ${min} より古い"
      fail=1
    fi
    if [ "${f}" = "Kantoku/Cargo.lock" ] && [ "${name}" = "libsqlite3-sys" ]; then
      kantoku_sqlite=$((kantoku_sqlite + 1))
    fi
  done < "${d}/pkgs.txt"
done < "${d}/locks.txt"

if [ "${kantoku_sqlite}" -ne 1 ]; then
  echo "NG: Kantoku/Cargo.lock の libsqlite3-sys の数が ${kantoku_sqlite} 個（ちょうど 1 個のはず）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
