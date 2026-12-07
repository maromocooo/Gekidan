#!/usr/bin/env bash
# daihon-check: agent-context/s1-c4
# def-hash: sha256:930f59ed62b1834181f27bb537eae8455e64418634b8ce46716489388ec81f32
# Daihon の見本 examples/v2 を一時フォルダに写し、
# `daihon context --scenario done-notify --json` が purpose・overview・requirements・steps を持つ JSON を出すことと、
# `daihon context --scenario nobody` が終了コード 1 で、シナリオ nobody がないと出すことを確かめる。
# 前のチェック（s1-c1〜s1-c3）の `daihon context` は台本を変えないので、写した直後の状態で確かめる。
set -u

if [ -d "${HOME}/Gekidan/.tools/bin" ]; then
  PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからないため、この環境では実行できない"
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからないため、この環境では実行できない"
  exit 77
fi

# 見本の原本: リポジトリの Daihon/examples/v2 を優先し、なければ ~/Gekidan のもの
src=""
if [ -d "Daihon/examples/v2" ]; then
  src="$(pwd)/Daihon/examples/v2"
elif [ -d "${HOME}/Gekidan/Daihon/examples/v2" ]; then
  src="${HOME}/Gekidan/Daihon/examples/v2"
else
  echo "Daihon/examples/v2 が見つからないため、この環境では実行できない"
  exit 77
fi

if [ -d "${HOME}/Gekidan/.tmp" ]; then
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-agent-context-s1-c4.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

cp -R "${src}" "${d}/try-context" || { echo "NG: 見本を一時フォルダに写せない"; exit 1; }
cd "${d}/try-context" || { echo "NG: 一時フォルダに入れない"; exit 1; }

# 1 つ目: --json
daihon context --scenario done-notify --json >"${d}/out1.json" 2>"${d}/err1.txt"
code1=$?

if ! jq -e 'type == "object"' "${d}/out1.json" >/dev/null 2>&1; then
  got="$(head -c 200 "${d}/out1.json" "${d}/err1.txt" 2>/dev/null | tr '\n' ' ')"
  echo "NG: daihon context --scenario done-notify --json（終了コード ${code1}）が JSON のオブジェクトを出さない: ${got}"
  exit 1
fi

missing=""
for k in purpose overview requirements steps; do
  if ! jq -e --arg k "${k}" 'has($k)' "${d}/out1.json" >/dev/null 2>&1; then
    missing="${missing} ${k}"
  fi
done
if [ -n "${missing}" ]; then
  echo "NG: daihon context --scenario done-notify --json の JSON に次のキーがない:${missing}"
  exit 1
fi

# 2 つ目: 一覧にないシナリオ
daihon context --scenario nobody >"${d}/out2.txt" 2>&1
code2=$?

if [ "${code2}" -ne 1 ]; then
  echo "NG: daihon context --scenario nobody の終了コードが 1 でない（${code2}）"
  exit 1
fi
if ! grep -q 'nobody' "${d}/out2.txt" || ! grep -q 'ありません\|ない\|not found\|unknown' "${d}/out2.txt"; then
  got="$(head -n 3 "${d}/out2.txt" | tr '\n' ' ')"
  echo "NG: daihon context --scenario nobody にシナリオ nobody がないと出ない: ${got}"
  exit 1
fi

exit 0
