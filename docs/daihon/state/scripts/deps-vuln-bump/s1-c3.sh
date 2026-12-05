#!/usr/bin/env bash
# daihon-check: deps-vuln-bump/s1-c3
# def-hash: sha256:e10c02b8b0a72e39c187ea925a88f68e153ae9ea65a4c9c7130754e7c41eaeaf
# Daihon と Kantoku の各パッケージの rust_version が決めた値のままかを確かめる。
set -u
export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからない"
  exit 77
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 が見つからない"
  exit 77
fi

root="$(pwd)"
d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
for repo in Daihon Kantoku; do
  if [ ! -d "${root}/${repo}" ]; then
    echo "NG: ${repo} のフォルダが無い"
    exit 1
  fi
  if ! (cd "${root}/${repo}" && cargo metadata --no-deps --offline --format-version 1) >"${d}/${repo}.json" 2>"${d}/${repo}.err"; then
    echo "NG: ${repo} で cargo metadata が失敗した: $(tail -n 1 "${d}/${repo}.err")"
    exit 1
  fi
  echo "== ${repo}"
  python3 -I -c 'import json,sys
for p in json.load(open(sys.argv[1]))["packages"]:
    print(p["name"], p.get("rust_version"))' "${d}/${repo}.json" | tee "${d}/${repo}.txt"
done

check() {
  repo="$1"; name="$2"; want="$3"
  got="$(awk -v n="${name}" '$1 == n { print $2; exit }' "${d}/${repo}.txt")"
  if [ -z "${got}" ]; then
    echo "NG: ${repo} に ${name} のパッケージが無い"
    fail=1
  elif [ "${got}" != "${want}" ] && [ "${got}" != "${want}.0" ]; then
    echo "NG: ${repo} の ${name} の rust_version が ${got} （期待は ${want}）"
    fail=1
  fi
}

check Kantoku kantoku-core 1.89
check Kantoku kantoku-judge 1.89
check Kantoku kantoku-cli 1.89
check Kantoku kantoku-app 1.90
check Daihon daihon 1.89
check Daihon daihon-core 1.89

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: rust_version はどれも期待どおり"
exit 0
