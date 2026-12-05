#!/usr/bin/env bash
# daihon-check: summary-no-commit/s2-c2
# def-hash: sha256:4fb86457552599928674605c5e72eb07ef8473b5db687245271e30ea7a8c93d5
# commit が無いリポジトリで daihon diff --json が JSON の配列（5 件以上）を出し、session-start と session-archive を含むか確かめる
set -u

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/daihon" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "daihon か Daihon/examples/v2 が無いので実行できない"
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無いので実行できない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
W="${d}/try-nocommit"
mkdir -p "${W}" && cp -R "${ROOT}/Daihon/examples/v2/." "${W}/" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}" && git init -q || { echo "NG: git init に失敗した"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" daihon diff --json > "${W}/d.json" 2> "${W}/d.err"
echo $? > "${W}/dj.code"
jq -e 'type == "array" and length >= 5' "${W}/d.json" > /dev/null 2>&1
jqcode=$?

fail=0
code="$(tr -d '[:space:]' < "${W}/dj.code")"
if [ "${code}" != "0" ]; then
  echo "NG: dj.code が 0 でない（${code}）: $(head -n 1 "${W}/d.err")"
  fail=1
fi
if [ "${jqcode}" != "0" ]; then
  echo "NG: jq -e 'type == \"array\" and length >= 5' の終了コードが 0 でない（${jqcode}）: $(head -c 200 "${W}/d.json" | tr '\n' ' ')"
  fail=1
fi
for id in session-start session-archive; do
  if ! grep -q -- "${id}" "${W}/d.json"; then
    echo "NG: d.json に「${id}」の文字列が無い"
    fail=1
  fi
done

[ "${fail}" -eq 0 ] || exit 1
exit 0
