#!/usr/bin/env bash
# daihon-check: version-set-pin/s2-c2
# def-hash: sha256:87cf9126b680ee5c8dc650e0db9aa05926c71539bef8f0528832024f9e6ff9ef
# .tools/bin の kantoku と sakka の --version と build-info の 1 行めが
# 「kantoku <版>」「sakka <版>」で、<版> が s2-c1 で読む版（Kantoku と Sakka の版が書いてある所）と同じかを確かめる。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

for t in kantoku sakka; do
  if [ ! -x ".tools/bin/${t}" ]; then
    echo ".tools/bin/${t} が無いか実行できない（この環境では確かめられない）"
    exit 77
  fi
done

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
  ' "$1" 2>/dev/null
}

# Cargo.lock の name = "<名前>" の [[package]] の version
lock_pkg_version() {
  awk -v want="$2" '
    /^\[\[package\]\]/ { name = ""; next }
    /^name = "/ { s = $0; sub(/^name = "/, "", s); sub(/".*$/, "", s); name = s; next }
    /^version = "/ && name == want { s = $0; sub(/^version = "/, "", s); sub(/".*$/, "", s); print s; exit }
  ' "$1" 2>/dev/null
}

# s2-c1 で読む版（14 か所）
labels=()
values=()
fail=0
add() {
  labels+=("$1")
  values+=("$2")
  if [ -z "$2" ]; then
    echo "NG: s2-c1 で読む ${1} の version が読めない"
    fail=1
  fi
}
for c in crates/kantoku-cli crates/kantoku-core crates/kantoku-judge src-tauri; do
  add "Kantoku/${c}/Cargo.toml [package]" "$(toml_pkg_version "Kantoku/${c}/Cargo.toml")"
done
for p in kantoku-cli kantoku-core kantoku-judge kantoku-app; do
  add "Kantoku/Cargo.lock ${p}" "$(lock_pkg_version Kantoku/Cargo.lock "${p}")"
done
add "Kantoku/package.json .version" "$(json_get Kantoku/package.json '.version')"
add "Kantoku/package-lock.json .version" "$(json_get Kantoku/package-lock.json '.version')"
add "Kantoku/package-lock.json .packages[\"\"].version" "$(json_get Kantoku/package-lock.json '.packages[""].version')"
add "Kantoku/src-tauri/tauri.conf.json .version" "$(json_get Kantoku/src-tauri/tauri.conf.json '.version')"
add "Sakka/Cargo.toml [package]" "$(toml_pkg_version Sakka/Cargo.toml)"
add "Sakka/Cargo.lock sakka" "$(lock_pkg_version Sakka/Cargo.lock sakka)"
[ "${fail}" -eq 0 ] || exit 1

# 4 つのコマンドを実行し、1 行めを読む
run_first_line() {
  # $1: 道具, $2: 引数, $3: 出力を置くファイル
  ".tools/bin/${1}" "${2}" >"${3}" 2>"${3}.err"
  local code=$?
  if [ "${code}" -ne 0 ]; then
    echo "NG: .tools/bin/${1} ${2} が終了コード ${code} で終わった: $(head -n 1 "${3}.err")"
    return 1
  fi
  return 0
}

i=0
for spec in "kantoku --version" "kantoku build-info" "sakka --version" "sakka build-info"; do
  tool="${spec%% *}"
  arg="${spec#* }"
  out="${d}/out${i}"
  i=$((i + 1))
  if ! run_first_line "${tool}" "${arg}" "${out}"; then
    fail=1
    continue
  fi
  first="$(head -n 1 "${out}")"
  echo ".tools/bin/${spec} の 1 行め: ${first}"
  j=0
  while [ "${j}" -lt "${#values[@]}" ]; do
    want="${tool} ${values[${j}]}"
    if [ "${first}" != "${want}" ]; then
      echo "NG: .tools/bin/${spec} の 1 行めが「${first}」で、s2-c1 で読む ${labels[${j}]} の版から決まる「${want}」と違う"
      fail=1
      break
    fi
    j=$((j + 1))
  done
done

[ "${fail}" -eq 0 ] || exit 1
echo "OK: 4 つのコマンドの 1 行めが kantoku/sakka ${values[0]} で、s2-c1 で読む版と同じ"
exit 0
