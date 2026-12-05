#!/usr/bin/env bash
# daihon-check: tool-build-info/s1-c1
# def-hash: sha256:96797bf5ff7210b2b74dea74031bf6f22d675ce833dcdf6aeb902124826d7d19
# daihon と sakka の --version / build-info --json / build-info を確かめる
set -u

command -v jq >/dev/null 2>&1 || { echo "jq が無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

for tool in daihon sakka; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "${tool} が PATH に無い"
    exit 77
  fi

  # --version
  "${tool}" --version >"${d}/${tool}.ver" 2>/dev/null
  lines="$(awk 'END { print NR }' "${d}/${tool}.ver")"
  first="$(head -n 1 "${d}/${tool}.ver")"
  if [ "${lines}" != "1" ]; then
    ng "${tool} --version の出力が 1 行でない（${lines} 行）"
  fi
  case "${first}" in
    "${tool} "*) ;;
    *) ng "${tool} --version が '${tool} ' で始まらない: ${first}" ;;
  esac
  ver="${first#"${tool} "}"

  # build-info --json
  "${tool}" build-info --json >"${d}/${tool}.json" 2>"${d}/${tool}.json.err"
  code=$?
  if [ "${code}" -ne 0 ]; then
    ng "${tool} build-info --json の終了コードが ${code}"
    cat "${d}/${tool}.json.err"
  fi
  keys="$(jq -c 'keys' "${d}/${tool}.json" 2>/dev/null)"
  if [ "${keys}" != '["commit","name","source","source_check","source_hash","source_hash_now","version"]' ]; then
    ng "${tool} build-info --json のキーが違う: ${keys}"
  fi
  name="$(jq -r '.name' "${d}/${tool}.json" 2>/dev/null)"
  [ "${name}" = "${tool}" ] || ng "${tool} の name が違う: ${name}"
  jver="$(jq -r '.version' "${d}/${tool}.json" 2>/dev/null)"
  [ -n "${ver}" ] && [ "${jver}" = "${ver}" ] || ng "${tool} の version（${jver}）が --version の版（${ver}）と違う"
  ctype="$(jq -r '.commit | type' "${d}/${tool}.json" 2>/dev/null)"
  commit="$(jq -r '.commit' "${d}/${tool}.json" 2>/dev/null)"
  if [ "${ctype}" = "null" ]; then
    :
  elif [ "${ctype}" = "string" ] && printf '%s' "${commit}" | grep -Eq '^[0-9a-fA-F]{40}$'; then
    :
  else
    ng "${tool} の commit が 40 桁の 16 進数でも null でもない: ${commit}"
  fi
  hash="$(jq -r '.source_hash' "${d}/${tool}.json" 2>/dev/null)"
  printf '%s' "${hash}" | grep -Eq '^sha256:[0-9a-fA-F]{64}$' || ng "${tool} の source_hash の形が違う: ${hash}"
  src="$(jq -r '.source' "${d}/${tool}.json" 2>/dev/null)"
  if [ -z "${src}" ] || [ "${src}" = "null" ] || [ ! -f "${src}/Cargo.toml" ]; then
    ng "${tool} の source が Cargo.toml のあるフォルダでない: ${src}"
  fi
  check="$(jq -r '.source_check' "${d}/${tool}.json" 2>/dev/null)"
  [ "${check}" = "same" ] || ng "${tool} の source_check が same でない: ${check}"

  # build-info（--json なし）
  "${tool}" build-info >"${d}/${tool}.txt" 2>"${d}/${tool}.txt.err"
  code=$?
  if [ "${code}" -ne 0 ]; then
    ng "${tool} build-info の終了コードが ${code}"
    cat "${d}/${tool}.txt.err"
  fi
  if [ -z "${hash}" ] || [ "${hash}" = "null" ] || ! grep -Fq -- "${hash}" "${d}/${tool}.txt"; then
    ng "${tool} build-info の出力に source_hash（${hash}）が無い"
  fi
  grep -Fq '同じ' "${d}/${tool}.txt" || ng "${tool} build-info の出力に「同じ」が無い"
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
