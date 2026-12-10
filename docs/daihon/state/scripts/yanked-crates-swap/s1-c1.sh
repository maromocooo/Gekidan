#!/usr/bin/env bash
# daihon-check: yanked-crates-swap/s1-c1
# def-hash: sha256:fa54b6f9bd7595a59149303c5c5bbd353d76879ea440b396c6d91323396a40d1
# 4 つの Cargo.lock の serde・serde_core・serde_derive の版を読み、
# どれにも 3 つの名前があり、1.0.229 が無く、同じ控えの中では 3 つの版が同じかを確かめる。
set -u

fail=0
for lock in Daihon/Cargo.lock Kantoku/Cargo.lock Sakka/Cargo.lock gekidan/Cargo.lock; do
  if [ ! -f "${lock}" ]; then
    echo "NG: ${lock} が無い"
    fail=1
    continue
  fi
  # [[package]] ごとに name と version を組にして、serde の 3 つの名前だけ出す（"名前 版" の形）
  pairs="$(awk '
    function flush() {
      if (name == "serde" || name == "serde_core" || name == "serde_derive") {
        print name " " ver
      }
      name = ""; ver = ""
    }
    /^\[\[package\]\]/ { if (inpkg) flush(); inpkg = 1; next }
    /^\[/ { if (inpkg) flush(); inpkg = 0; next }
    inpkg && /^name = "/ { s = $0; sub(/^name = "/, "", s); sub(/".*$/, "", s); name = s; next }
    inpkg && /^version = "/ { s = $0; sub(/^version = "/, "", s); sub(/".*$/, "", s); ver = s; next }
    END { if (inpkg) flush() }
  ' "${lock}")"

  for n in serde serde_core serde_derive; do
    if ! printf '%s\n' "${pairs}" | awk -v n="${n}" '$1 == n { found = 1 } END { exit found ? 0 : 1 }'; then
      echo "NG: ${lock} に name = \"${n}\" の [[package]] が無い"
      fail=1
    fi
  done

  bad="$(printf '%s\n' "${pairs}" | awk '$2 == "1.0.229" { print $1 }' | tr '\n' ' ')"
  if [ -n "${bad}" ]; then
    echo "NG: ${lock} に 1.0.229 の版がある（${bad% }）"
    fail=1
  fi

  vers="$(printf '%s\n' "${pairs}" | awk 'NF >= 2 { print $2 }' | sort -u)"
  nvers="$(printf '%s\n' "${vers}" | awk 'NF > 0' | wc -l | tr -d ' ')"
  if [ "${nvers}" -gt 1 ]; then
    echo "NG: ${lock} の serde・serde_core・serde_derive の版が揃っていない（$(printf '%s\n' "${pairs}" | tr '\n' ',' | sed 's/,$//')）"
    fail=1
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
