#!/usr/bin/env bash
# daihon-check: rust-version-true/s1-c1
# def-hash: sha256:53aa2455c6cdc3ec468255a31c3a76e67a79085612f815abb92830900c946810
# 各リポジトリの cargo metadata で rust_version の宣言を確かめる
set -u
export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then echo "cargo が無い"; exit 77; fi
if ! command -v jq >/dev/null 2>&1; then echo "jq が無い"; exit 77; fi

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
fail=0

check_repo() {
  repo="$1"; shift
  out="${d}/${repo}.txt"
  if ! (cd "${repo}" && cargo metadata --no-deps --offline --format-version 1 | jq -r '.packages[] | "\(.name) \(.rust_version)"') >"${out}" 2>"${d}/${repo}.err"; then
    echo "NG: ${repo} で cargo metadata が失敗した: $(head -n 1 "${d}/${repo}.err")"
    fail=1
    return
  fi
  echo "== ${repo}"; cat "${out}"
  for spec in "$@"; do
    name="${spec%%=*}"; ver="${spec#*=}"
    if ! grep -Eq "^${name} ${ver//./\\.}(\\.0)?$" "${out}"; then
      got="$(grep -E "^${name} " "${out}" | head -n 1)"
      echo "NG: ${repo} で ${name} ${ver} の行が出ない（出たのは: ${got:-なし}）"
      fail=1
    fi
  done
  nulls="$(grep -E ' null$' "${out}" | tr '\n' ',' )"
  if [ -n "${nulls}" ]; then
    echo "NG: ${repo} で null と出るパッケージがある: ${nulls}"
    fail=1
  fi
}

check_repo Daihon daihon=1.89 daihon-core=1.89
check_repo Sakka sakka=1.89
check_repo Kantoku kantoku-core=1.89 kantoku-judge=1.89 kantoku-cli=1.89 kantoku-app=1.90

exit "${fail}"
