#!/usr/bin/env bash
# daihon-check: write-script/s1-c1
# def-hash: sha256:b1c95706ad27688eb4e4af80dbb051db6ec73dcff2f58357c40126d41915c89a
# 台本のない新しいリポジトリで `sakka prompt --root .` を実行し、
# 「このセッションでやること」のモードが「新規作成（台本はまだありません）」で、
# `daihon init --v2 --project <id>` で雛形を作る案内が入っていることを確かめる。
set -u

if ! command -v sakka >/dev/null 2>&1 && [ -d "${HOME}/Gekidan/.tools/bin" ]; then
  PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
fi
if ! command -v sakka >/dev/null 2>&1; then
  echo "sakka が見つからないため、この環境では実行できない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
mkdir "${d}/try-write"
cd "${d}/try-write" || { echo "NG: 一時フォルダに入れない"; exit 1; }
git init -q || { echo "NG: git init に失敗した"; exit 1; }

out="${d}/prompt.txt"
sakka prompt --root . >"${out}" 2>"${d}/err.txt"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: sakka prompt が終了コード ${code} で終わった: $(head -n 3 "${d}/err.txt" | tr '\n' ' ')"
  exit 1
fi

# 「# 2. このセッションでやること」から次の区切り（==========）までを抜き出す
section="$(awk '/^# 2\. このセッションでやること/{f=1} f && /^==========/{exit} f{print}' "${out}")"
if [ -z "${section}" ]; then
  echo "NG: 「このセッションでやること」の節が出力にない"
  exit 1
fi

plain="$(printf '%s\n' "${section}" | sed 's/\*\*//g')"
if ! printf '%s\n' "${plain}" | grep -F 'モード:' | grep -F -q '新規作成（台本はまだありません）'; then
  echo "NG: 「このセッションでやること」のモードが「新規作成（台本はまだありません）」になっていない: $(printf '%s\n' "${plain}" | grep -F 'モード' | head -n 1)"
  exit 1
fi

if ! printf '%s\n' "${section}" | grep -F -q 'daihon init --v2 --project <id>'; then
  echo "NG: 「このセッションでやること」に \`daihon init --v2 --project <id>\` で雛形を作る案内がない"
  exit 1
fi
if ! printf '%s\n' "${section}" | grep -F 'daihon init --v2 --project <id>' | grep -F -q '雛形'; then
  echo "NG: \`daihon init --v2 --project <id>\` の案内が雛形を作るものになっていない"
  exit 1
fi

echo "OK: モードは新規作成（台本はまだありません）で、daihon init --v2 --project <id> で雛形を作る案内がある"
exit 0
