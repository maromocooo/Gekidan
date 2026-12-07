#!/usr/bin/env bash
# daihon-check: agent-context/s1-c3
# def-hash: sha256:89f10e30f43edf3d36b296e00fda3bebf2198b3b21524ef9e4c68fa3ed32a802
# Daihon の見本 examples/v2 を一時フォルダに写し、担当を決めずに `daihon context` を実行すると
# 「担当シナリオ: session-start」と出る（最優先で待っているもののない session-start が選ばれる）ことを確かめる。
# 前のチェック（s1-c1・s1-c2）の `daihon context --scenario ...` は台本を変えないので、写した直後の状態で確かめる。
set -u

if [ -d "${HOME}/Gekidan/.tools/bin" ]; then
  PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからないため、この環境では実行できない"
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
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-agent-context-s1-c3.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

cp -R "${src}" "${d}/try-context" || { echo "NG: 見本を一時フォルダに写せない"; exit 1; }
cd "${d}/try-context" || { echo "NG: 一時フォルダに入れない"; exit 1; }

daihon context >"${d}/out.txt" 2>&1
code=$?

if ! grep -q '担当シナリオ: session-start' "${d}/out.txt"; then
  got="$(grep '担当シナリオ' "${d}/out.txt" | head -n 1)"
  if [ -z "${got}" ]; then
    got="$(head -n 3 "${d}/out.txt" | tr '\n' ' ')"
  fi
  echo "NG: daihon context（終了コード ${code}）に「担当シナリオ: session-start」が出ない: ${got}"
  exit 1
fi

exit 0
