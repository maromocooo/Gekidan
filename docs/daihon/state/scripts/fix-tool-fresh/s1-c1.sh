#!/usr/bin/env bash
# daihon-check: fix-tool-fresh/s1-c1
# def-hash: sha256:6ee6a264e3b11b41699918ddf6da9e714e78772a7ae1860baa6fead21a894fef
# kantoku --version / build-info --json / build-info の出力を確かめる。
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for cmd in kantoku jq; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "SKIP: ${cmd} が見つからない"
    exit 77
  fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# 1) kantoku --version
kantoku --version > "${d}/ver.txt" 2>"${d}/ver.err"
vcode=$?
nlines="$(grep -c '' "${d}/ver.txt")"
vline="$(head -n 1 "${d}/ver.txt")"
if [ "${nlines}" != "1" ]; then
  ng "--version の出力が 1 行でない（${nlines} 行, 終了コード ${vcode}）"
fi
case "${vline}" in
  "kantoku "*) ;;
  *) ng "--version の出力が 'kantoku ' で始まらない: ${vline}" ;;
esac
ver="${vline#kantoku }"

# 2) kantoku build-info --json
kantoku build-info --json > "${d}/bi.json" 2>"${d}/bi.err"
jcode=$?
if [ "${jcode}" != "0" ]; then
  ng "build-info --json の終了コードが 0 でない（${jcode}）: $(head -n 3 "${d}/bi.err" | tr '\n' ' ')"
fi
hash=""
if jq -e 'type == "object"' "${d}/bi.json" >/dev/null 2>&1; then
  keys="$(jq -c 'keys' "${d}/bi.json")"
  want='["commit","name","source","source_check","source_hash","source_hash_now","version"]'
  [ "${keys}" = "${want}" ] || ng "keys が違う: ${keys}"

  name="$(jq -r '.name' "${d}/bi.json")"
  [ "${name}" = "kantoku" ] || ng "name が kantoku でない: ${name}"

  jver="$(jq -r '.version' "${d}/bi.json")"
  [ "${jver}" = "${ver}" ] || ng "version が --version の版と違う: json=${jver} / --version=${ver}"

  if ! jq -e '.commit == null or ((.commit | type) == "string" and (.commit | test("^[0-9a-fA-F]{40}$")))' "${d}/bi.json" >/dev/null; then
    ng "commit が 40 桁の 16 進数でも null でもない: $(jq -c '.commit' "${d}/bi.json")"
  fi

  if jq -e '(.source_hash | type) == "string" and (.source_hash | test("^sha256:[0-9a-fA-F]{64}$"))' "${d}/bi.json" >/dev/null; then
    hash="$(jq -r '.source_hash' "${d}/bi.json")"
  else
    ng "source_hash が sha256: と 64 桁の 16 進数でない: $(jq -c '.source_hash' "${d}/bi.json")"
  fi

  src="$(jq -r '.source // ""' "${d}/bi.json")"
  if [ -z "${src}" ] || [ ! -f "${src}/Cargo.toml" ]; then
    ng "source が Cargo.toml のあるフォルダでない: ${src}"
  fi

  sc="$(jq -r '.source_check' "${d}/bi.json")"
  [ "${sc}" = "same" ] || ng "source_check が same でない: ${sc}"
else
  ng "build-info --json の出力が JSON のオブジェクトでない"
fi

# 3) kantoku build-info
kantoku build-info > "${d}/bi.txt" 2>"${d}/bi2.err"
tcode=$?
if [ "${tcode}" != "0" ]; then
  ng "build-info の終了コードが 0 でない（${tcode}）: $(head -n 3 "${d}/bi2.err" | tr '\n' ' ')"
fi
if [ -n "${hash}" ]; then
  grep -F -q -- "${hash}" "${d}/bi.txt" || ng "build-info の出力に source_hash（${hash}）がない"
else
  ng "source_hash が取れず、build-info の出力と比べられない"
fi
grep -F -q -- "同じ" "${d}/bi.txt" || ng "build-info の出力に「同じ」がない"

if [ "${fail}" = "0" ]; then
  echo "OK: --version / build-info --json / build-info とも期待どおり"
  exit 0
fi
exit 1
