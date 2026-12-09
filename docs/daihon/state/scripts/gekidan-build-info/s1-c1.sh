#!/usr/bin/env bash
# daihon-check: gekidan-build-info/s1-c1
# def-hash: sha256:869829f3aa9b94ffcd01635a68e4c327faa3a91ec6f0648bac3536a2f7db0d06
# gekidan がビルドの情報を出す: 自分用のビルドの置き場（.tmp/gekidan-target）でビルドし、
# --version・build-info --json・build-info を確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
command -v cargo >/dev/null 2>&1 || { echo "cargo が無いので実行できない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無いので実行できない"; exit 77; }

ROOT="$(pwd)"
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"

# 定義どおりの置き場を使う。この回で新しく作ったときだけ、終わりに片づける。
had_tmp=1; [ -d "${ROOT}/.tmp" ] || had_tmp=0
had_target=1; [ -d "${CARGO_TARGET_DIR}" ] || had_target=0

d="$(mktemp -d)"
cleanup() {
  rm -rf "${d}"
  if [ "${had_target}" -eq 0 ]; then rm -rf "${CARGO_TARGET_DIR}"; fi
  if [ "${had_tmp}" -eq 0 ]; then rmdir "${ROOT}/.tmp" 2>/dev/null; fi
  return 0
}
trap cleanup EXIT

if ! scripts/build-gekidan.sh >"${d}/build.log" 2>&1; then
  tail -n 20 "${d}/build.log"
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi

G="$(scripts/tools-dir.sh)/gekidan"
[ -x "${G}" ] || { echo "NG: ${G} が無い"; exit 1; }

src_real="$(cd gekidan && pwd -P)"

# --version
"${G}" --version >"${d}/ver.out" 2>/dev/null
code=$?
[ "${code}" -eq 0 ] || { echo "NG: --version の終了コードが ${code}"; exit 1; }
lines="$(awk 'END { print NR }' "${d}/ver.out")"
[ "${lines}" -eq 1 ] || { echo "NG: --version の出力が 1 行でない（${lines} 行）"; exit 1; }
ver_line="$(cat "${d}/ver.out")"
case "${ver_line}" in
  "gekidan "*) ;;
  *) echo "NG: --version の出力が「gekidan 」で始まらない: ${ver_line}"; exit 1 ;;
esac
ver="${ver_line#gekidan }"

# build-info --json
"${G}" build-info --json >"${d}/bi.json" 2>"${d}/bi.err"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: build-info --json の終了コードが ${code}（$(head -n 1 "${d}/bi.err")）"
  exit 1
fi
keys="$(jq -c 'keys' "${d}/bi.json" 2>/dev/null)" || { echo "NG: build-info --json の出力が JSON でない"; exit 1; }
want='["commit","name","source","source_check","source_hash","source_hash_now","version"]'
[ "${keys}" = "${want}" ] || { echo "NG: build-info --json のキーが違う: ${keys}"; exit 1; }

name="$(jq -r '.name' "${d}/bi.json")"
[ "${name}" = "gekidan" ] || { echo "NG: name が gekidan でない: ${name}"; exit 1; }

jver="$(jq -r '.version' "${d}/bi.json")"
[ "${jver}" = "${ver}" ] || { echo "NG: version（${jver}）が --version の版（${ver}）と違う"; exit 1; }

jq -e '.commit == null or ((.commit | type) == "string" and (.commit | test("^[0-9a-fA-F]{40}$")))' "${d}/bi.json" >/dev/null \
  || { echo "NG: commit が 40 桁の 16 進数でも null でもない: $(jq -c '.commit' "${d}/bi.json")"; exit 1; }

jq -e '(.source_hash | type) == "string" and (.source_hash | test("^sha256:[0-9a-fA-F]{64}$"))' "${d}/bi.json" >/dev/null \
  || { echo "NG: source_hash の形が違う: $(jq -c '.source_hash' "${d}/bi.json")"; exit 1; }
shash="$(jq -r '.source_hash' "${d}/bi.json")"

jsrc="$(jq -r '.source' "${d}/bi.json")"
if [ "${jsrc}" != "${src_real}" ]; then
  # 出た場所の実体も見て比べる（同じ場所を指していれば同じとみなす）
  jsrc_real="$(cd "${jsrc}" 2>/dev/null && pwd -P)"
  [ "${jsrc_real}" = "${src_real}" ] || { echo "NG: source（${jsrc}）がルートの gekidan フォルダの実体（${src_real}）でない"; exit 1; }
fi

chk="$(jq -r '.source_check' "${d}/bi.json")"
[ "${chk}" = "same" ] || { echo "NG: source_check が same でない: ${chk}"; exit 1; }

# build-info（--json なし）
"${G}" build-info >"${d}/bi.txt" 2>"${d}/bi.err"
code=$?
[ "${code}" -eq 0 ] || { echo "NG: build-info の終了コードが ${code}"; exit 1; }
grep -qF -- "${shash}" "${d}/bi.txt" || { echo "NG: build-info の出力に source_hash（${shash}）が無い"; exit 1; }
grep -qF -- "同じ" "${d}/bi.txt" || { echo "NG: build-info の出力に「同じ」が無い"; exit 1; }

exit 0
