#!/usr/bin/env bash
# daihon-check: deps-vuln-bump/s1-c3
# def-hash: sha256:93bb7a391c51929cf92542b3e62e6d80b4ce45167acaf49a047da235879becce
# Daihon と Kantoku で cargo metadata --no-deps を実行し、パッケージの rust_version を確かめる。
set -u
export PATH="${HOME}/.cargo/bin:${PATH}"
command -v cargo >/dev/null 2>&1 || { echo "cargo が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
fail=0

for r in Daihon Kantoku; do
  [ -f "${r}/Cargo.toml" ] || { echo "${r}/Cargo.toml が無い"; exit 1; }
  if ! (cd "${r}" && cargo metadata --no-deps --offline --format-version 1) > "${d}/${r}.json" 2> "${d}/${r}.err"; then
    echo "${r}: cargo metadata が失敗した"; cat "${d}/${r}.err"; exit 1
  fi
  echo "== ${r}"
  jq -r '.packages[] | "\(.name)\t\(.rust_version)\t\(.manifest_path)"' "${d}/${r}.json"
done

rv() { jq -r --arg n "$2" '[.packages[] | select(.name == $n) | .rust_version] | if length == 1 then (.[0] | tostring) else "MISSING" end' "${d}/$1.json"; }

for p in kantoku-core kantoku-judge; do
  v="$(rv Kantoku "${p}")"
  [ "${v}" = "1.89" ] || { echo "NG: ${p} の rust_version が ${v} （期待 1.89）"; fail=1; }
done
v="$(rv Kantoku kantoku-cli)"
[ "${v}" = "1.80" ] || { echo "NG: kantoku-cli の rust_version が ${v} （期待 1.80）"; fail=1; }

# デスクトップのアプリ本体（Tauri の src-tauri/Cargo.toml のパッケージ）
app="$(jq -r '[.packages[] | select(.manifest_path | endswith("/src-tauri/Cargo.toml"))] | if length == 1 then "\(.[0].name)\t\(.[0].rust_version)" else "MISSING" end' "${d}/Kantoku.json")"
if [ "${app}" = "MISSING" ]; then
  echo "NG: デスクトップのアプリ本体のパッケージ（src-tauri）が見つからない"; fail=1
else
  an="${app%%	*}"; av="${app#*	}"
  [ "${av}" = "1.80" ] || { echo "NG: デスクトップのアプリ本体 ${an} の rust_version が ${av} （期待 1.80）"; fail=1; }
fi

n="$(jq '.packages | length' "${d}/Daihon.json")"
[ "${n}" = "2" ] || { echo "NG: Daihon のパッケージが ${n} 個 （期待 2）"; fail=1; }
nn="$(jq '[.packages[] | select(.rust_version != null)] | length' "${d}/Daihon.json")"
[ "${nn}" = "0" ] || { echo "NG: Daihon に rust_version が null でないパッケージがある"; fail=1; }

[ "${fail}" = 0 ] && echo "OK: rust_version は期待どおり"
exit "${fail}"
