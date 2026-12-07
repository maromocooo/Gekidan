#!/usr/bin/env bash
# daihon-check: fix-cwd-and-next/s2-c1
# def-hash: sha256:d990e16cfb4b5b64b0c073e713375398a70e269442762cd06fdab1237026c8b9
# 見本の台本を一時フォルダに写し、commit の前に準備 H（session-handoff/s1-c1 を定義・記録・スクリプトから除く）をしてから
# git の commit を 1 つ作り、そこで --root なしで kantoku fix を回す。
# 終了コード 0・最後の空でない行が「判定: merge してよい」で始まる・その直前の空でない行に commit と git status がある・
# git status --short に fixed.txt が出る、を確かめる。
set -u

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

src="${root}/Daihon/examples/v2"
sample="${root}/Daihon/examples/sample-project"
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if ! command -v git >/dev/null 2>&1; then echo "git が見つからない"; exit 77; fi
if ! command -v jq >/dev/null 2>&1; then echo "jq が見つからない"; exit 77; fi
if [ ! -d "${src}" ]; then echo "Daihon/examples/v2 が見つからない"; exit 77; fi
if [ ! -x "${sample}/sample-cli" ]; then echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-fixnext1"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1

# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く
H="${d}/h"
mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" \
  && cp "${H}/sh.md" daihon/scenarios/session-handoff.md \
  && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" \
  && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json \
  && rm -f daihon/state/scripts/session-handoff/s1-c1.sh \
  || { echo "NG: 準備 H に失敗"; exit 1; }

git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

SAMPLE_CLI_FULL=1 PATH="${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "${d}/out.txt" 2> "${d}/err.txt"
code=$?
git status --short > "${d}/status.txt" 2>&1

echo "kantoku fix の終了コード: ${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

grep -v '^[[:space:]]*$' "${d}/out.txt" > "${d}/nonempty.txt"
last="$(tail -n 1 "${d}/nonempty.txt")"
prev="$(tail -n 2 "${d}/nonempty.txt" | sed -n '1p')"
n="$(wc -l < "${d}/nonempty.txt" | tr -d ' ')"

# 1. 終了コードが 0
if [ "${code}" -ne 0 ]; then
  ng "kantoku fix の終了コードが ${code}"
  sed -n '1,10p' "${d}/err.txt"
fi

# 2. 最後の空でない行が「判定: merge してよい」で始まる
case "${last}" in
  "判定: merge してよい"*) ;;
  *) ng "最後の空でない行が「判定: merge してよい」で始まらない: ${last}" ;;
esac

# 3. その直前の空でない行に commit と git status がどちらもある
if [ "${n}" -lt 2 ]; then
  ng "標準出力の空でない行が 2 行に満たない"
else
  case "${prev}" in *commit*) ;; *) ng "直前の空でない行に commit が無い: ${prev}" ;; esac
  case "${prev}" in *"git status"*) ;; *) ng "直前の空でない行に git status が無い: ${prev}" ;; esac
fi

# 4. git status --short に fixed.txt が出る
if ! grep -q 'fixed\.txt' "${d}/status.txt"; then
  ng "git status --short に fixed.txt が出ない"
  sed -n '1,10p' "${d}/status.txt"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力"
  sed -n '1,60p' "${d}/out.txt"
  exit 1
fi
echo "ok: 終了コード 0、最後の行は「${last}」、直前の行に commit と git status があり、git status --short に fixed.txt が出る"
exit 0
